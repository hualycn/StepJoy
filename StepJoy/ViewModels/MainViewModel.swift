//
//  MainViewModel.swift
//  StepJoy
//
//  职责：状态编排，串联线路、HealthKit、持久化与进度计算，供 UI 使用。
//  依赖：HealthDataProvider、RouteProviding、ProgressStoring、ProgressCalculating、CelebrationRule。
//  被谁使用：RootTabView（经 ContentView 注入）。
//

import Foundation
import SwiftData
import Observation

@MainActor
@Observable
final class MainViewModel {
    private let healthProvider: HealthDataProvider
    private let routeProvider: RouteProviding
    private let store: ProgressStoring
    private let calculator: ProgressCalculating
    private let celebrationRules: [CelebrationRule]
    /// 直接持有的模型上下文：用于每日步数缓存（DailyStepRecord）的查询与写入。
    private let modelContext: ModelContext

    var routes: [Route] = []
    var currentRoute: Route?
    var currentProgress: RouteProgress?
    var routeSummaries: [RouteSummary] = []
    var todaySteps = 0
    var todayDistance = 0.0
    var todayCalories = 0.0
    var todayActiveMinutes = 0
    /// 最近7天平均每日行进距离（米），用于预估完成天数
    var recentAvgDailyDistance: Double = 0
    /// 最近7天每日步数/距离数据（含今日，今日为实时数据）
    var weeklyData: [DailyStepRecord] = []
    var progressResult: RouteProgressResult = .zero
    /// 当前线路上的虚拟位置（GCJ-02，与底图坐标系一致，由里程插值得出）。无坐标/无线路时为 nil。
    private(set) var virtualPosition: (latitude: Double, longitude: Double)?
    var celebratedNode: RouteNode?
    var authorizationDenied = false
    var errorMessage: String?
    /// 首次加载中：UI 用它展示占位，避免健康数据返回前显示 0 让用户以为数据丢失。
    var isLoading = true
    /// 最近一次成功同步的时间，用于界面上标注"数据更新于 …"。
    var lastSyncAt: Date?

    /// 健康数据变化监听的去抖间隔：步数与距离两个查询会接连回调，合并为一次同步。
    private static let observationDebounce: Duration = .milliseconds(600)
    private var isObserving = false
    private var isSyncing = false
    private var observedSyncTask: Task<Void, Never>?
    /// 每日数据的「定稿」阈值（天）：日期距今达到该天数后，成功取数即定稿，之后不再重复查询。
    /// 距今不足该天数的日期视为可能还在变化（手表延迟同步），每次同步都重新查 HealthKit 覆盖。
    private static let dailyFinalizeThresholdDays = 3

    init(
        healthProvider: HealthDataProvider,
        routeProvider: RouteProviding,
        store: ProgressStoring,
        calculator: ProgressCalculating,
        celebrationRules: [CelebrationRule],
        modelContext: ModelContext
    ) {
        self.healthProvider = healthProvider
        self.routeProvider = routeProvider
        self.store = store
        self.calculator = calculator
        self.celebrationRules = celebrationRules
        self.modelContext = modelContext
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

        return RouteProgressViewModel(
            prevName: prevName,
            nextName: nextName,
            remaining: result.remaining,
            nodes: nodes
        )
    }

    /// - Parameter requestHealthAuthorization: 首次启动引导中会自行解释并请求授权，
    ///   因此首启流程先传 false，等用户看完说明后再触发系统弹窗，避免弹窗盖在欢迎页上。
    func loadAll(requestHealthAuthorization: Bool = true) async {
        defer { isLoading = false }
        // 先请求 HealthKit 授权：refreshToday() 必须拿到授权后才能读到今日数据。
        // 授权失败（用户拒绝/设备不可用）不阻断本地线路加载，仅标记授权状态供 UI 降级。
        if requestHealthAuthorization {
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
        }

        do {
            let state = try store.loadState()
            lastSyncAt = state.lastSyncAt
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
            // 未请求授权时（首启引导阶段）跳过健康数据读取，等引导结束后统一同步。
            if requestHealthAuthorization {
                await refreshToday()
            }
        } catch {
            errorMessage = describe(error)
        }
    }

    /// - Parameter requestsAuthorization: false 表示用户明确暂不授权（引导里选择"先看看"），
    ///   此时只做本地数据刷新与降级标记，不再弹系统授权框。
    /// - Parameter refreshWeeklyHistory: true 时强制重新向 HealthKit 拉取近 7 天历史（下拉刷新用）。
    func syncFromHealth(
        requestsAuthorization: Bool = true,
        refreshWeeklyHistory: Bool = false
    ) async {
        // 重入保护：回前台刷新、手动刷新、监听回调可能同时触发。
        if isSyncing { return }
        isSyncing = true
        defer { isSyncing = false }

        do {
            // 同步目标必须在函数入口锁定：后面要等系统授权、等 HealthKit 查询，
            // 这期间用户完全可能切换线路。如果等到 await 之后再取 currentRoute，
            // 整段增量会记到"切换后的新线路"上，新线路会被瞬间填满——
            // 首启尤其明显：全局游标还停在安装时刻，一次补记就能把新线路记满。
            let targetRoute = currentRoute

            if requestsAuthorization {
                try await healthProvider.requestAuthorization()
                authorizationDenied = false
            }
            // 授权成功后开启变化监听（幂等）。
            startObserving()

            let state = try store.loadState()
            // 全局增量游标 + 锚点：所有线路共用一套，切换线路不会让同一笔数据被重复计入多条线路。
            // 首次同步（无游标）从安装时刻起算，避免把安装之前的历史数据一次性计入线路。
            let since = state.lastSyncAt ?? state.installDate
            // 固定 fetch 截止时间：把"查询"与"记账"锁定在同一时间戳，便于诊断与回放。
            let fetchEnd = Date.now
            let previous = progressResult
            // 锚点查询保证每笔样本只计一次：即使健康数据频繁变化触发多次同步也不会重复累加。
            let increment = try await healthProvider.fetchIncrement(
                from: since,
                anchor: HealthSyncAnchor(steps: state.stepAnchor, distance: state.distanceAnchor)
            )

            // 只有"取这段增量时仍被选中的线路"才接收它。未选线路期间（引导中、
            // 或刚安装还没挑线路）产生的步数不补记到之后选中的线路上——
            // 否则换线瞬间会把这段历史一次性算进新线路，表现为"新线路直接完成了"。
            if let targetRoute {
                let target = (try? store.loadProgress(for: targetRoute))
                    ?? RouteProgress(totalSteps: 0, totalDistance: 0, route: targetRoute)
                target.totalSteps += increment.snapshot.steps
                target.totalDistance += increment.snapshot.distance
                target.updatedAt = .now
                try store.saveProgress(target)
                // 同步期间用户可能已经切走：进度对象仍然更新（回报给切换前的线路），
                // 但只有它仍是当前线路时才回填给界面。
                if targetRoute.id == currentRoute?.id {
                    currentProgress = target
                }
            }

            // 同步成功即推进全局游标与锚点（即使增量为 0，也无论当前有没有选中线路）。
            // 未选线路时也要推进：否则这段数据会一直挂在游标后面，等用户选了线路再一次性补记，
            // 这正是"首启后切换线路，新线路立刻完成"的成因。
            state.stepAnchor = increment.anchor.steps
            state.distanceAnchor = increment.anchor.distance
            state.lastSyncAt = fetchEnd
            try store.saveState(state)
            lastSyncAt = fetchEnd

            recompute()
            triggerCelebration(from: previous, to: progressResult)
            buildSummaries()
            // 今日数据与增量同步解耦：无论当前线路是否就绪，都刷新今日数据。
            await refreshToday()
            // 刷新每周趋势数据（HealthKit 为准 + 今日实时 + 跨天滚动缓存）
            await loadWeeklyData(forceRefresh: refreshWeeklyHistory)
        } catch {
            if let healthError = error as? HealthError,
               healthError == .authorizationDenied || healthError == .dataUnavailable {
                authorizationDenied = true
            }
            errorMessage = describe(error)
            // 增量同步失败不阻塞今日数据刷新：授权后单独重试读取今日数据。
            await refreshToday()
            await loadWeeklyData(forceRefresh: refreshWeeklyHistory)
        }
    }

    /// 手动刷新（首页/线路页下拉刷新）：重新同步健康数据，并强制重取近 7 天历史。
    func refreshAll() async {
        await syncFromHealth(refreshWeeklyHistory: true)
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
        // 一次取回全部线路进度建索引，避免对每条线路各查一次表。
        let progresses = (try? store.loadAllProgress()) ?? [:]
        var summaries: [RouteSummary] = []

        for route in routes {
            let done = progresses[route.id]?.totalDistance ?? 0
            let percent = route.totalDistance > 0 ? min(done / route.totalDistance * 100, 100) : 0
            summaries.append(
                RouteSummary(
                    route: route,
                    doneDistance: done,
                    percent: percent,
                    totalSteps: progresses[route.id]?.totalSteps ?? 0
                )
            )
        }

        routeSummaries = summaries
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
            // 卡路里与活动分钟按步数估算（每步约0.04大卡，每分钟约100步）
            todayCalories = Double(todaySteps) * 0.04
            todayActiveMinutes = max(todaySteps / 100, 0)
        } catch {
            // 未授权/数据不可用时标记授权状态，供 UI 展示降级卡片，而不是静默显示 0。
            if let healthError = error as? HealthError,
               healthError == .authorizationDenied || healthError == .dataUnavailable {
                authorizationDenied = true
            }
        }
        // 刷新最近7天平均距离
        await refreshRecentAverage()
    }

    /// 查询最近7天（含今日）的平均每日行进距离。
    private func refreshRecentAverage() async {
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: end)) else { return }
        do {
            let week = try await healthProvider.fetchTotal(from: start, to: end)
            // 分母取「已安装天数」与 7 的较小值：新用户不会被尚未使用的那几天稀释，
            // 也不会出现除以 0 的情况（至少按 1 天算）。
            let installedDays = calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(for: (try? store.loadState())?.installDate ?? end),
                to: calendar.startOfDay(for: end)
            ).day ?? 6
            let divisor = Double(max(min(installedDays + 1, 7), 1))
            recentAvgDailyDistance = week.distance / divisor
        } catch {
            // 查询失败时保持旧值
        }
    }

    // MARK: - 每周数据（HealthKit 为准 + 跨天滚动缓存）

    /// 加载最近 7 天每日步数/距离数据。
    ///
    /// 数据来源与缓存规则：
    /// - 今天：始终使用 HealthKit 实时值（todaySteps/todayDistance），不写缓存；
    /// - 今天之前：以 HealthKit 为准，"是否已定稿"决定要不要重新查询：
    ///   · 未定稿（含旧版遗留的 nil）→ 每次同步都重新查 HealthKit 并覆盖缓存；
    ///   · 已定稿 → 直接用缓存，不再查询；
    ///   · 取数成功后，距今天数达到 `dailyFinalizeThresholdDays` 才标记为已定稿，
    ///     因此最近两天的数据会随每次同步刷新，解决 Apple Watch 延迟同步导致的偏低；
    /// - 查询失败时退回缓存值（缓存也没有则用 0 占位），并保持未定稿状态，下次同步自动重试。
    ///
    /// - Parameter forceRefresh: true 表示忽略定稿状态，强制重取近 7 天历史（下拉刷新用）。
    func loadWeeklyData(forceRefresh: Bool = false) async {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let dates: [Date] = (0..<7).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today)
        }
        guard let earliest = dates.first else { return }

        // 1. 取出本区间缓存（同一天可能有多条历史脏数据，取首条即可）
        let descriptor = FetchDescriptor<DailyStepRecord>(
            predicate: #Predicate { record in
                record.date >= earliest && record.date <= today
            },
            sortBy: [SortDescriptor(\.date)]
        )
        let cached = (try? modelContext.fetch(descriptor)) ?? []

        // 2. 逐天决定数据来源
        var result: [DailyStepRecord] = []
        for date in dates {
            // 今天：实时值，不缓存
            if calendar.isDate(date, inSameDayAs: today) {
                result.append(DailyStepRecord(date: date, steps: todaySteps, distance: todayDistance))
                continue
            }

            let cachedForDay = cached.first { calendar.isDate($0.date, inSameDayAs: date) }
            let daysAgo = calendar.dateComponents([.day], from: date, to: today).day ?? 0
            // 已定稿且非强刷：直接用缓存，不再查 HealthKit
            if !forceRefresh, let cachedForDay, cachedForDay.isFinalized == true {
                result.append(cachedForDay)
                continue
            }

            if let snapshot = await fetchDailySnapshot(for: date, calendar: calendar) {
                let isFinalized = daysAgo >= Self.dailyFinalizeThresholdDays
                upsertDailyRecord(
                    date: date,
                    snapshot: snapshot,
                    cached: cachedForDay,
                    isFinalized: isFinalized
                )
                result.append(DailyStepRecord(date: date, steps: snapshot.steps, distance: snapshot.distance))
            } else {
                // 取数失败：退回缓存（保持未定稿，下次同步重试），没有缓存才用 0 占位
                result.append(cachedForDay ?? DailyStepRecord(date: date, steps: 0, distance: 0))
            }
        }

        modelContext.saveAndLog()
        weeklyData = result.sorted { $0.date < $1.date }
    }

    /// 查询某一天（本地时区自然日 00:00 ~ 次日 00:00）的 HealthKit 步数与距离；失败返回 nil。
    private func fetchDailySnapshot(for date: Date, calendar: Calendar) async -> (steps: Int, distance: Double)? {
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: date) ?? date.addingTimeInterval(86400)
        do {
            let snapshot = try await healthProvider.fetchTotal(from: date, to: dayEnd)
            return (snapshot.steps, snapshot.distance)
        } catch {
            return nil
        }
    }

    /// 用 HealthKit 结果覆盖当天缓存；没有缓存记录时新建一条。同一天只更新首条，避免产生重复行。
    private func upsertDailyRecord(
        date: Date,
        snapshot: (steps: Int, distance: Double),
        cached: DailyStepRecord?,
        isFinalized: Bool
    ) {
        if let cached {
            cached.steps = snapshot.steps
            cached.distance = snapshot.distance
            cached.isFinalized = isFinalized
        } else {
            modelContext.insert(
                DailyStepRecord(
                    date: date,
                    steps: snapshot.steps,
                    distance: snapshot.distance,
                    isFinalized: isFinalized
                )
            )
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
