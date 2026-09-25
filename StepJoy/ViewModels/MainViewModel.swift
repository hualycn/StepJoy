//
//  MainViewModel.swift
//  StepJoy
//
//  职责：状态编排，串联线路、HealthKit、持久化与进度计算，供 UI 使用。
//  依赖：HealthDataProvider、RouteProviding、ProgressStoring、ProgressCalculating、CelebrationRule。
//  被谁使用：MainScreen（经 ContentView 注入）。
//

import Foundation
import Observation

@MainActor
@Observable
final class MainViewModel {
    private let healthProvider: HealthDataProvider
    private let routeProvider: RouteProviding
    private let store: ProgressStoring
    private let calculator: ProgressCalculating
    private let celebrationRules: [CelebrationRule]

    var routes: [Route] = []
    var currentRoute: Route?
    var currentProgress: RouteProgress?
    var routeSummaries: [RouteSummary] = []
    var todaySteps = 0
    var todayDistance = 0.0
    /// 安装 App 以来的全局累计（所有线路进度之和），与当前选中线路无关。
    var lifetimeSteps = 0
    var lifetimeDistance = 0.0
    var progressResult: RouteProgressResult = .zero
    /// 当前线路上的虚拟位置（GCJ-02，与底图坐标系一致，由里程插值得出）。无坐标/无线路时为 nil。
    private(set) var virtualPosition: (latitude: Double, longitude: Double)?
    var celebratedNode: RouteNode?
    var authorizationDenied = false
    var errorMessage: String?

    /// 健康数据变化监听的去抖间隔：步数与距离两个查询会接连回调，合并为一次同步。
    private static let observationDebounce: Duration = .milliseconds(600)
    private var isObserving = false
    private var isSyncing = false
    private var observedSyncTask: Task<Void, Never>?

    init(
        healthProvider: HealthDataProvider,
        routeProvider: RouteProviding,
        store: ProgressStoring,
        calculator: ProgressCalculating,
        celebrationRules: [CelebrationRule] = [NodeCrossedRule()]
    ) {
        self.healthProvider = healthProvider
        self.routeProvider = routeProvider
        self.store = store
        self.calculator = calculator
        self.celebrationRules = celebrationRules
    }

    var sortedSegments: [RouteSegment] {
        currentRoute?.segments.sorted { $0.order < $1.order } ?? []
    }

    /// 当前线路节点坐标（与 routeNodeDistances 对齐）。
    var routeCoordinates: [(latitude: Double?, longitude: Double?)] {
        sortedSegments.map { ($0.node.latitude, $0.node.longitude) }
    }

    /// 当前线路节点距起点里程（单调递增，末项为总长）。
    var routeNodeDistances: [Double] {
        sortedSegments.map(\.distanceFromStart)
    }

    var displayModel: RouteProgressViewModel? {
        guard currentRoute != nil else { return nil }
        let segments = sortedSegments
        let result = progressResult
        let doneDistance = currentProgress?.totalDistance ?? 0

        let nodes = RouteDisplayBuilder.nodeItems(
            segments: segments,
            doneDistance: doneDistance,
            nextIndex: result.nextIndex
        )

        let prevName = result.prevIndex.flatMap { segments.indices.contains($0) ? segments[$0].node.name : nil }
        let nextName = result.nextIndex.flatMap { segments.indices.contains($0) ? segments[$0].node.name : nil }
        let nextEmoji = result.nextIndex.flatMap { segments.indices.contains($0) ? segments[$0].node.emoji : nil }
        let nextDesc = result.nextIndex.flatMap { segments.indices.contains($0) ? segments[$0].node.nodeDescription : nil }

        return RouteProgressViewModel(
            routeName: currentRoute?.name ?? "",
            routeSummary: currentRoute?.summary ?? "",
            routeEmoji: currentRoute?.emoji ?? "",
            prevName: prevName,
            nextName: nextName,
            nextEmoji: nextEmoji,
            nextDescription: nextDesc,
            remaining: result.remaining,
            overallPercent: result.overallPercent,
            segmentPercent: result.segmentPercent,
            nodes: nodes,
            totalSteps: currentProgress?.totalSteps ?? 0,
            totalDistance: doneDistance,
            todaySteps: todaySteps,
            todayDistance: todayDistance
        )
    }

    func loadAll() async {
        // 先请求 HealthKit 授权：refreshToday() 必须拿到授权后才能读到今日数据。
        // 授权失败（用户拒绝/设备不可用）不阻断本地线路加载，仅标记授权状态供 UI 降级。
        do {
            try await healthProvider.requestAuthorization()
            authorizationDenied = false
        } catch {
            if let healthError = error as? HealthError,
               healthError == .authorizationDenied || healthError == .dataUnavailable {
                authorizationDenied = true
            } else {
                errorMessage = describe(error)
            }
        }

        do {
            let state = try store.loadState()
            routes = try routeProvider.loadRoutes()

            // 仅恢复用户曾选中的线路；首次使用不默认选线，保持为空，
            // 由主界面引导用户点击右上角「选择线路」主动挑选。
            if let saved = state.currentRoute {
                currentRoute = routes.first(where: { $0.id == saved.id })
            }

            buildSummaries()
            if let route = currentRoute {
                currentProgress = try store.loadProgress(for: route)
            }
            recompute()
            await refreshToday()
        } catch {
            errorMessage = describe(error)
        }
    }

    func syncFromHealth() async {
        // 重入保护：回前台刷新、手动刷新、监听回调可能同时触发。
        if isSyncing { return }
        isSyncing = true
        defer { isSyncing = false }

        do {
            try await healthProvider.requestAuthorization()
            authorizationDenied = false
            // 授权成功后开启变化监听（幂等）。
            startObserving()

            if let route = currentRoute {
                let state = try store.loadState()
                // 全局增量游标：所有线路共用，切换线路不会让同一时间窗的步数被重复计入多条线路。
                // nil = 尚未同步过任何数据，首次从最早期限开始拉取（由 HealthKit 按授权时间窗返回）。
                let since = state.lastSyncAt ?? .distantPast
                // 同步目标锁定为 fetch 开始时的当前线路：即使 fetch 期间发生线路切换，
                // 这段增量也只计入切换前的线路，不会落入切换后的线路。
                let target = (try? store.loadProgress(for: route)) ?? RouteProgress(totalSteps: 0, totalDistance: 0, route: route)
                let previous = progressResult
                let increment = try await healthProvider.fetchIncrement(from: since, to: .now)

                target.totalSteps += increment.steps
                target.totalDistance += increment.distance
                target.updatedAt = .now
                try store.saveProgress(target)
                if route.id == currentRoute?.id {
                    currentProgress = target
                }

                // 同步成功即推进全局游标（即使增量为 0），保证每笔数据只计一次。
                state.lastSyncAt = .now
                try store.saveState(state)

                recompute()
                triggerCelebration(from: previous, to: progressResult)
                buildSummaries()
            }
            // 今日数据与增量同步解耦：无论当前线路是否就绪，都刷新今日数据。
            await refreshToday()
        } catch {
            if let healthError = error as? HealthError,
               healthError == .authorizationDenied || healthError == .dataUnavailable {
                authorizationDenied = true
            }
            errorMessage = describe(error)
            // 增量同步失败不阻塞今日数据刷新：授权后单独重试读取今日数据。
            await refreshToday()
        }
    }

    /// 重新申请健康数据授权（授权被拒/禁用后的“去授权”入口）。
    /// - Returns: true 表示系统授权弹窗仍可触发；false 表示系统无法再次弹窗，
    ///   需由 UI 引导用户前往系统设置手动开启。
    func requestAuthorizationAgain() async -> Bool {
        if await healthProvider.isAuthorizationUndetermined() {
            await syncFromHealth()
            return true
        }
        return false
    }

    // MARK: - 健康数据变化监听

    /// 授权成功后开启健康数据变化监听（幂等，可重复调用）。
    func startObserving() {
        guard !isObserving else { return }
        isObserving = true
        healthProvider.startObservingChanges { [weak self] in
            Task { @MainActor in
                self?.scheduleObservedSync()
            }
        }
    }

    /// 停止监听（视图销毁时调用）。
    func stopObserving() {
        guard isObserving else { return }
        isObserving = false
        observedSyncTask?.cancel()
        observedSyncTask = nil
        healthProvider.stopObservingChanges()
    }

    /// 监听回调去抖：短时间内的多次变化通知合并为一次增量同步。
    private func scheduleObservedSync() {
        observedSyncTask?.cancel()
        observedSyncTask = Task { @MainActor in
            try? await Task.sleep(for: Self.observationDebounce)
            if Task.isCancelled { return }
            await syncFromHealth()
        }
    }

    /// 切换线路：先把全局游标以来的增量同步到切换前的线路，再切换到目标线路。
    /// 切换后的线路不接收任何历史增量补偿——只累计选中期间产生的步数/距离。
    func switchRoute(to route: Route) async {
        guard route.id != currentRoute?.id else { return }
        // 1. 同步增量到切换前的线路并推进全局游标；失败不阻断切换，增量会在后续同步中补计。
        await syncFromHealth()
        // 2. 切换到目标线路：只加载其既有进度，不追加任何增量。
        do {
            let state = try store.loadState()
            state.currentRoute = route
            try store.saveState(state)

            currentRoute = route
            currentProgress = try store.loadProgress(for: route)
            recompute()
        } catch {
            errorMessage = describe(error)
        }
    }

    func clearCelebration() {
        celebratedNode = nil
    }

    private func buildSummaries() {
        var summaries: [RouteSummary] = []
        var lifetimeSteps = 0
        var lifetimeDistance = 0.0

        for route in routes {
            // 每笔健康增量只计入同步时的选中线路，因此各线路进度求和即安装以来的全局总量（不重复）。
            let progress = try? store.loadProgress(for: route)
            let done = progress?.totalDistance ?? 0
            lifetimeSteps += progress?.totalSteps ?? 0
            lifetimeDistance += done
            let percent = route.totalDistance > 0 ? min(done / route.totalDistance * 100, 100) : 0
            summaries.append(RouteSummary(route: route, doneDistance: done, percent: percent))
        }

        routeSummaries = summaries
        self.lifetimeSteps = lifetimeSteps
        self.lifetimeDistance = lifetimeDistance
    }

    private func recompute() {
        let segments = sortedSegments
        let distances = segments.map(\.distanceFromStart)
        let distance = currentProgress?.totalDistance ?? 0
        progressResult = calculator.calculate(distance: distance, nodeDistances: distances)
        let coords = segments.map { ($0.node.latitude, $0.node.longitude) }
        virtualPosition = RoutePositionCalculator.position(
            coordinates: coords,
            nodeDistances: distances,
            distance: distance
        )
    }

    private func refreshToday() async {
        let startOfDay = Calendar.current.startOfDay(for: .now)
        do {
            let today = try await healthProvider.fetchTotal(from: startOfDay, to: .now)
            todaySteps = today.steps
            todayDistance = today.distance
        } catch {
            // 未授权/数据不可用时标记授权状态，供 UI 展示降级卡片，而不是静默显示 0。
            if let healthError = error as? HealthError,
               healthError == .authorizationDenied || healthError == .dataUnavailable {
                authorizationDenied = true
            }
        }
    }

    private func triggerCelebration(from previous: RouteProgressResult, to current: RouteProgressResult) {
        guard celebrationRules.contains(where: { $0.shouldCelebrate(from: previous, to: current) }) else { return }
        if let crossedIndex = previous.nextIndex, crossedIndex < sortedSegments.count {
            celebratedNode = sortedSegments[crossedIndex].node
        }
    }

    private func describe(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}