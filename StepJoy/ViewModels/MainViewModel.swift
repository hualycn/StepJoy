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
    /// 最近 7 天平均每日行进距离（米），用于预估完成天数。
    /// 口径与首页「日均」一致：7 个自然日的距离合计 ÷ 7（分母恒为 7）。
    var recentAvgDailyDistance: Double = 0
    /// 最近7天每日步数/距离数据（含今日，今日为实时数据）
    var weeklyData: [DailyStepRecord] = []
    var progressResult: RouteProgressResult = .zero
    /// 当前线路上的虚拟位置（GCJ-02，与底图坐标系一致，由里程插值得出）。无坐标/无线路时为 nil。
    private(set) var virtualPosition: (latitude: Double, longitude: Double)?
    /// 待展示的节点庆祝队列：一次同步可能跨过多个节点（例如隔了几天没打开 App），
    /// 逐个展示而不是只庆祝最靠前的那一个，后面的节点不会"静默点亮"。
    private var celebrationQueue: [RouteNode] = []
    /// 当前应展示的庆祝节点（队列头部）；由 RootTabView 的顶部横幅消费。
    var celebratedNode: RouteNode? { celebrationQueue.first }
    /// 刚刚走完整条线路的线路名；由 RootTabView 展示"你走完了整条线路"横幅。
    private(set) var finishedRouteName: String?
    var authorizationDenied = false
    var errorMessage: String?
    /// 首次加载中：UI 用它展示占位，避免健康数据返回前显示 0 让用户以为数据丢失。
    var isLoading = true
    /// 最近一次成功同步的时间，用于界面上标注"数据更新于 …"。
    var lastSyncAt: Date?
    /// `todaySteps` / `todayDistance` 当前代表的是哪一天（自然日零点）。
    ///
    /// 为什么需要它：这两个值是**内存态**，跨天后只有"当日读取成功"才会被覆盖。
    /// 之前没有任何日期标记，于是 00:05 打开 App 时，卡片标题写着"今日步数"、
    /// 数字却还是昨天的（App 整夜留在前台、回前台那次同步被在途同步挡掉、或今日查询失败时都会这样）。
    /// nil 表示还没成功读到过今天的值（界面应给占位与"数据还没更新"提示，而不是显示旧数字）。
    private(set) var todayDataDay: Date?
    /// 本次运行是否为首次安装（启动时还没有任何持久化状态）。
    /// 首次安装不自动请求健康授权、也不自动同步：这些交给引导流程在用户看懂产品后再触发。
    private(set) var isFirstLaunch = false
    /// 首启引导是否已完成（来自 AppState.hasCompletedOnboarding）。false 时界面应重新展示引导。
    private(set) var hasCompletedOnboarding = false

    /// 今日数据是否已经读到（当日读取成功过）。
    ///
    /// false 时界面不要显示步数/距离的具体数字：既可能是"今天还没走"，
    /// 也可能是"健康数据还没更新"，而 0 会把前者当成事实陈述。
    var hasFreshTodayData: Bool {
        guard let todayDataDay else { return false }
        return Calendar.current.isDate(todayDataDay, inSameDayAs: .now)
    }

    /// 健康数据变化监听的去抖间隔：步数与距离两个查询会接连回调，合并为一次同步。
    private static let observationDebounce: Duration = .milliseconds(600)
    private var isObserving = false
    private var isSyncing = false
    /// 健康数据变化（含后台投递唤醒）触发的那次同步结束后的收尾钩子。
    /// 由 `JourneySyncCoordinator` 装配成同一条收尾链路，保证后台也能更新线路进度、
    /// 伙伴差距与桌面组件快照，而不是再写一套后台专用逻辑。
    var onObservedSyncFinished: (@MainActor () async -> Void)?
    /// 在途同步期间又被要求同步：结束后补跑一次（见 `syncFromHealth` 的重入处理）。
    private var hasPendingSync = false
    /// 补跑时是否需要强制刷新近 7 天历史（下拉刷新期间被挡掉的那次需要）。
    private var pendingSyncNeedsWeeklyHistory = false
    private var observedSyncTask: Task<Void, Never>?
    /// 每日数据的「定稿」阈值（天）：日期距今达到该天数后，成功取数即定稿，之后不再重复查询。
    /// 距今不足该天数的日期视为可能还在变化（手表延迟同步），每次同步都重新查 HealthKit 覆盖。
    private static let dailyFinalizeThresholdDays = 3
    /// 历史数据（过去几天）与 7 天均值的重查节流窗口。
    /// 健康数据每次变化都会触发增量同步，但"过去几天走了多少"和"7 天均值"变化很慢，
    /// 没必要每次都重查 HealthKit（否则走路时每 0.6 秒会打约 8 次查询）。
    private static let historyRefreshInterval: TimeInterval = 10 * 60
    private static let averageRefreshInterval: TimeInterval = 60 * 60
    private var lastHistoryRefreshAt: Date?
    private var lastAverageRefreshAt: Date?
    /// 最近一次重排近 7 天的日期：跨天后必须立刻重排，否则图表日期轴会停在昨天。
    private var lastWeeklyDay: Date?
    /// 「近 7 天日均」的窗口长度（天）：预估完成天数与首页日均共用同一口径，分母固定取该值，
    /// 不随安装天数变化（否则 HealthKit 里安装前的历史数据会把日均放大）。
    static let recentAverageDays: Double = 7
    /// 步数 → 卡路里 / 活动分钟的估算系数。
    /// 本 App 只申请「步数」「步行+跑步距离」两类读取权限，因此消耗与时长是估算值，
    /// 界面上已明确标注"按步数估算"，不要把它当成健康 App 里的真实能量数据。
    private static let kcalPerStep = 0.04
    private static let stepsPerActiveMinute = 100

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

    /// 当前线路的整体完成度（0~1）：全 App 与桌面组件共用同一口径。
    /// 分子 = 累计里程 currentProgress.totalDistance，分母 = 线路总长 route.totalDistance
    /// （见 Route.overallProgressFraction），取整统一四舍五入。
    /// 首页圆环、线路页「整体进度」卡、桌面组件快照都以它为准，避免各处口径不一致。
    var overallProgressFraction: Double {
        currentRoute?.overallProgressFraction(doneDistance: currentProgress?.totalDistance ?? 0) ?? 0
    }

    /// 首启（还没有任何持久化状态）不在这里请求授权：引导流程会先解释再触发系统弹窗，
    /// 避免弹窗盖在欢迎页上。是否需要授权由 `isFirstLaunch` 自行判断，调用方不必传参。
    func loadAll() async {
        defer { isLoading = false }

        do {
            isFirstLaunch = try !store.hasState()
            try await loadLocalState()
            // 非首启才自动请求授权：refreshToday() 必须拿到授权后才能读到今日数据。
            // 授权失败（用户拒绝/设备不可用）不阻断本地线路加载，仅标记授权状态供 UI 降级。
            if !isFirstLaunch {
                await requestHealthAuthorization()
            }
            // 首启时跳过健康数据读取，等引导结束后统一同步。
            if !isFirstLaunch {
                await refreshToday()
                // 启动时把近 7 天历史与日均补齐（沿用已定稿缓存，只有首启才会逐天查询）；
                // 后续增量同步按节流窗口决定是否重查。
                await refreshHistoryIfNeeded(force: false)
            }
            // 走到这里说明本地状态与健康数据都读到了，清掉可能残留的旧错误提示。
            errorMessage = nil
        } catch {
            errorMessage = describe(error)
        }
    }

    /// 本地状态是否已装载（线路 / 当前线路 / 进度 / 摘要）。
    private var hasLoadedLocalState = false

    /// 装载本地状态（不含任何健康数据读取与授权请求），并做历史脏数据清理。
    private func loadLocalState() async throws {
        let state = try store.loadState()
        hasCompletedOnboarding = state.hasCompletedOnboarding == true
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
        // 历史脏数据清理：早期版本可能在同一天写入多条缓存记录，先收敛成一天一条。
        deduplicateDailyRecords()
        // 伙伴线路进度同样去重：(伙伴, 线路) 只保留一条，避免查询命中 0 里程的那条。
        deduplicateCompanionProgress()
        hasLoadedLocalState = true
    }

    /// 幂等地确保本地状态已装载。
    ///
    /// 健康数据后台投递唤醒时界面可能没有出现（`loadAll` 不会跑），
    /// 此时若直接同步，`currentRoute` 还是 nil，增量会被按"当时没有选中线路"丢弃。
    func loadLocalStateIfNeeded() async {
        guard !hasLoadedLocalState else { return }
        do {
            try await loadLocalState()
        } catch {
            errorMessage = describe(error)
        }
    }

    /// - Parameter refreshWeeklyHistory: true 时强制重新向 HealthKit 拉取近 7 天历史（下拉刷新用）。
    ///
    /// 注意：这里刻意**不再顺带请求授权**。同步会被健康数据变化高频触发（走路时每 600ms 一次），
    /// 每次都去要一次权限既浪费、也容易在授权被拒时反复翻转状态；请求授权只在用户明确要求时发生
    /// （首启引导、「去授权」按钮），见 `requestHealthAuthorization()`。
    func syncFromHealth(refreshWeeklyHistory: Bool = false) async {
        // 重入保护：回前台刷新、手动刷新、监听回调可能同时触发。
        // 但**不能静默丢弃**：被挡掉的那一次往往正是"回前台"/"下拉刷新"，
        // 丢掉就表现为"打开 App，今日数据还是昨天的"。这里记下待补跑，等当前同步结束后补一次。
        if isSyncing {
            hasPendingSync = true
            pendingSyncNeedsWeeklyHistory = pendingSyncNeedsWeeklyHistory || refreshWeeklyHistory
            return
        }
        isSyncing = true
        var weekly = refreshWeeklyHistory
        repeat {
            hasPendingSync = false
            await performSync(refreshWeeklyHistory: weekly)
            weekly = pendingSyncNeedsWeeklyHistory
            pendingSyncNeedsWeeklyHistory = false
        } while hasPendingSync
        isSyncing = false
    }

    /// 同步的实际执行体（重入与补跑调度见 `syncFromHealth`）。
    private func performSync(refreshWeeklyHistory: Bool) async {
        // 跨天检查放在最前面：任何同步入口（启动/回前台/下拉/健康数据变化）都会先复位昨日残留。
        rolloverTodayIfNeeded()

        do {
            // 同步目标必须在函数入口锁定：后面要等系统授权、等 HealthKit 查询，
            // 这期间用户完全可能切换线路。如果等到 await 之后再取 currentRoute，
            // 整段增量会记到"切换后的新线路"上，新线路会被瞬间填满——
            // 首启尤其明显：全局游标还停在安装时刻，一次补记就能把新线路记满。
            let targetRoute = currentRoute

            // 授权成功后开启变化监听（幂等）。
            startObserving()

            let state = try store.loadState()
            // 全局增量游标 + 锚点：所有线路共用一套，切换线路不会让同一笔数据被重复计入多条线路。
            // 首次同步（无游标）从安装时刻起算，避免把安装之前的历史数据一次性计入线路。
            let since = state.lastSyncAt ?? state.installDate
            // 固定 fetch 截止时间：把"查询"与"记账"锁定在同一时间戳，便于诊断与回放。
            let fetchEnd = Date.now
            let previous = progressResult
            // 与 previous 配对的线路 id：从取 previous 到验收据之间隔着 await，
            // 这期间用户可能已经切走（切换线路时会跳过自己的同步直接改 currentRoute）。
            // 若此时用"新线路的 progressResult"去和"旧线路的 previous"比对，就会误判跨越节点，
            // 甚至误弹"你走完了整条线路"。因此庆祝只在"线路没变过"时才触发。
            let previousRouteID = currentRoute?.id
            // 锚点查询保证每笔样本只计一次：即使健康数据频繁变化触发多次同步也不会重复累加。
            let increment = try await healthProvider.fetchIncrement(
                from: since,
                anchor: HealthSyncAnchor(steps: state.stepAnchor, distance: state.distanceAnchor)
            )
            // 查询成功即证明读取授权可用，撤掉首页降级卡（见 markHealthAuthorizationAvailable）。
            markHealthAuthorizationAvailable()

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
            if currentRoute?.id == previousRouteID {
                triggerCelebration(from: previous, to: progressResult)
            }
            buildSummaries()
            // 今日数据每次都刷新：用户在走动时它变化最快。
            await refreshToday()
            // 近 7 天历史与日均按节流窗口重查（跨天/下拉刷新时立即重查）。
            await refreshHistoryIfNeeded(force: refreshWeeklyHistory)
            // 同步成功：清掉可能残留的旧错误提示，避免一次抖动之后红卡一直挂着。
            errorMessage = nil
        } catch {
            if let healthError = error as? HealthError,
               healthError == .authorizationDenied || healthError == .dataUnavailable {
                // 授权类问题统一由首页的降级卡提示，不再同时弹一张"数据读取失败"，避免两张卡打架。
                authorizationDenied = true
            } else {
                errorMessage = describe(error)
            }
            // 增量同步失败不阻塞今日数据刷新：授权后单独重试读取今日数据。
            await refreshToday()
            updateTodayBarFromLiveValues()
        }
    }

    /// 手动刷新（首页/线路页下拉刷新）：重新同步健康数据，并强制重取近 7 天历史。
    func refreshAll() async {
        // 后台同步（健康数据变化触发）正在跑时，原来的实现会直接 return，
        // 表现为"用户下拉了、界面没任何反应"。这里先等在途同步结束，再强制执行一次带历史刷新的同步。
        await waitForInFlightSync()
        await syncFromHealth(refreshWeeklyHistory: true)
    }

    /// 等待在途同步结束（最多 5 秒，避免异常情况下把下拉刷新的转圈一直挂住）。
    private func waitForInFlightSync() async {
        let step: Duration = .milliseconds(80)
        var waited: Duration = .zero
        while isSyncing, waited < .seconds(5) {
            try? await Task.sleep(for: step)
            waited += step
        }
    }

    /// 把「每天多条」的历史缓存收敛成一天一条：
    /// 同一天优先保留已定稿的记录，其次保留步数更多的那条（更接近晚到的完整数据），其余删除。
    private func deduplicateDailyRecords() {
        guard let all = try? modelContext.fetch(FetchDescriptor<DailyStepRecord>()) else { return }
        let calendar = Calendar.current
        var bestByDay: [Date: DailyStepRecord] = [:]
        var toDelete: [DailyStepRecord] = []

        for record in all {
            let day = calendar.startOfDay(for: record.date)
            guard let current = bestByDay[day] else {
                bestByDay[day] = record
                continue
            }
            let isNewFinalized = record.isFinalized == true
            let isCurrentFinalized = current.isFinalized == true
            let shouldKeepNew = (isNewFinalized && !isCurrentFinalized)
                || (isNewFinalized == isCurrentFinalized && record.steps > current.steps)
            if shouldKeepNew {
                toDelete.append(current)
                bestByDay[day] = record
            } else {
                toDelete.append(record)
            }
        }

        guard !toDelete.isEmpty else { return }
        for record in toDelete {
            modelContext.delete(record)
        }
        modelContext.saveAndLog()
    }

    /// 伙伴线路进度去重：同一 (伙伴, 线路) 只保留一条记录。
    ///
    /// 查询侧取的是 `.first`，一旦存在重复行（历史异常或并发插入），命中 0 里程的那条就会表现成
    /// "伙伴忽然回到起点"、地图上标记消失。
    ///
    /// 保留规则必须是"结算锚点更新（更近）的那条"，其次取 updatedAt 更晚的：
    /// 早先按"里程更大"保留，于是用户把伙伴"回到起点/拉回中间"之后，
    /// 去重又会把那条被淘汰的旧记录（里程更大）挑出来，等于把位置改了回去。
    private func deduplicateCompanionProgress() {
        guard let all = try? modelContext.fetch(FetchDescriptor<CompanionRouteProgress>()) else { return }
        var bestByPair: [String: CompanionRouteProgress] = [:]
        var toDelete: [CompanionRouteProgress] = []

        for record in all {
            let key = "\(record.companion.id.uuidString)|\(record.route.id.uuidString)"
            guard let current = bestByPair[key] else {
                bestByPair[key] = record
                continue
            }
            let recordAnchor = record.settledAt ?? record.updatedAt
            let currentAnchor = current.settledAt ?? current.updatedAt
            let isBetter = recordAnchor > currentAnchor
                || (recordAnchor == currentAnchor && record.updatedAt > current.updatedAt)
            if isBetter {
                toDelete.append(current)
                bestByPair[key] = record
            } else {
                toDelete.append(record)
            }
        }

        guard !toDelete.isEmpty else { return }
        for record in toDelete {
            modelContext.delete(record)
        }
        modelContext.saveAndLog()
    }

    /// 主动请求健康数据授权（首启引导、点「去授权」时调用）。
    /// 与增量同步分开：同步是高频的，授权请求只在用户明确要求时发生。
    func requestHealthAuthorization() async {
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

    /// 读到健康数据即认为授权可用，撤掉首页「还没读到健康数据」降级卡。
    ///
    /// 为什么需要在这里复位：HealthKit 的**读取**授权无法直接查询
    /// （`authorizationStatus(for:)` 只反映写入权限），而未授权时查询会抛
    /// `authorizationDenied`。也就是说 `authorizationDenied == true` 只会由"查询抛错"产生，
    /// 那么"查询成功"就是授权可用的可靠反向证据。
    ///
    /// 之前只有点「去授权」才会把标记清掉，于是"用户在系统设置里打开权限 → 回 App 下拉刷新"
    /// 这条最常见的恢复路径读得到数据、却一直挂着降级卡，还会让 `userSteps(on:)`
    /// 把今天当成"没读到"（伙伴影子模式随之停摆）。
    private func markHealthAuthorizationAvailable() {
        guard authorizationDenied else { return }
        authorizationDenied = false
    }

    /// 重新申请健康数据授权（授权被拒/禁用后的“去授权”入口）。
    /// - Returns: true 表示系统授权弹窗仍可触发；false 表示系统无法再次弹窗，
    ///   需由 UI 引导用户前往系统设置手动开启。
    func requestAuthorizationAgain() async -> Bool {
        if await healthProvider.isAuthorizationUndetermined() {
            await requestHealthAuthorization()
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
            // 健康数据变化（含后台投递唤醒）走同一条收尾链路：由 App 层装配
            // （见 JourneySyncCoordinator.bindBackgroundSync），界面不出现时也照样跑。
            await onObservedSyncFinished?()
        }
    }

    /// 切换线路：先把全局游标以来的增量同步到切换前的线路，再切换到目标线路。
    /// 切换后的线路不接收任何历史增量补偿——只累计选中期间产生的步数/距离。
    func switchRoute(to route: Route) async {
        guard route.id != currentRoute?.id else { return }
        // 0. 先等在途同步结束：syncFromHealth 有重入保护（isSyncing 时直接返回），
        //    不等的话切换会与"上一条线路的增量写入"并发，出现把旧线路的步数按新线路结算的窗口。
        //    等它结束后，下面这次同步才会真正执行（把增量记到切换前的线路上）。
        await waitForInFlightSync()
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
        // 先收掉"走完线路"的横幅（它优先展示），再逐条收节点横幅。
        if finishedRouteName != nil {
            finishedRouteName = nil
            return
        }
        guard !celebrationQueue.isEmpty else { return }
        celebrationQueue.removeFirst()
    }

    /// 重置当前线路的累计进度：里程与步数清零，重新从起点开始。
    ///
    /// 只影响用户自己的进度；伙伴在这条线路上的位置与旅行日记都不受影响。
    /// 但伙伴的**超越基准**必须一起清掉：用户回到起点后伙伴自然领先，
    /// 若沿用旧基准，下一次检测会把"伙伴本来就在前面"当成一次新超越，弹出"伙伴超过你"的误报。
    /// - Returns: 是否真的完成了重置（未选择线路、或保存失败时返回 false）。
    @discardableResult
    func resetCurrentRouteProgress() -> Bool {
        guard let route = currentRoute else { return false }
        let progress = (try? store.loadProgress(for: route))
            ?? RouteProgress(totalSteps: 0, totalDistance: 0, route: route)
        progress.totalSteps = 0
        progress.totalDistance = 0
        progress.updatedAt = .now
        do {
            try store.saveProgress(progress)
            currentProgress = progress
            clearCompanionOvertakeBaseline(for: route)
            recompute()
            buildSummaries()
            return true
        } catch {
            errorMessage = describe(error)
            return false
        }
    }

    /// 清空当前激活伙伴在这条线路上的超越基准（静默重建，不产生事件）。
    private func clearCompanionOvertakeBaseline(for route: Route) {
        guard let companions = try? modelContext.fetch(FetchDescriptor<Companion>()),
              let active = companions.first(where: { $0.isActive }),
              let progresses = try? modelContext.fetch(FetchDescriptor<CompanionRouteProgress>())
        else { return }

        var changed = false
        for progress in progresses where progress.companion.id == active.id && progress.route.id == route.id {
            progress.lastOvertakeLeaderRaw = nil
            changed = true
        }
        if changed { modelContext.saveAndLog() }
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
        let now = Date.now
        let startOfDay = Calendar.current.startOfDay(for: now)
        do {
            let today = try await healthProvider.fetchTotal(from: startOfDay, to: now)
            // 今日统计查询成功同样是授权可用的证据：授权一恢复，首页立刻恢复正常态。
            markHealthAuthorizationAvailable()
            todaySteps = today.steps
            todayDistance = today.distance
            // 卡路里与活动分钟按步数估算（系数见文件头的 kcalPerStep / stepsPerActiveMinute）。
            todayCalories = Double(todaySteps) * Self.kcalPerStep
            todayActiveMinutes = todaySteps / Self.stepsPerActiveMinute
            // 读到哪一天就记哪一天：跨天后没读到新数据时，界面据此显示占位而不是旧数字。
            todayDataDay = startOfDay
        } catch {
            // 读不到就当作"今天还没有数据"：绝不让上一天的数字继续以"今日"的身份留在界面上。
            // （今天稍早成功读到过的话保留那次结果，那是今天的数据，不是昨天的。）
            if !hasFreshTodayData {
                todaySteps = 0
                todayDistance = 0
                todayCalories = 0
                todayActiveMinutes = 0
            }
            // 未授权/数据不可用时标记授权状态，供 UI 展示降级卡片，而不是静默显示 0。
            if let healthError = error as? HealthError,
               healthError == .authorizationDenied || healthError == .dataUnavailable {
                authorizationDenied = true
            }
        }
    }

    /// 跨天复位：把内存里的"今日"值清零，并让今日数据回到"未读到"状态。
    ///
    /// 健康数据什么时候更新是系统的事，界面不能等它：只要 `todayDataDay` 不是今天，
    /// 现在这两个数字就是昨天的，必须先清掉，否则 00:05 打开 App 会看到
    /// "今日步数 8,000"（其实是昨天的）。
    ///
    /// - Parameter now: 注入当前时间，便于单测锁定跨天行为。
    /// - Returns: true 表示确实发生了跨天复位。
    @discardableResult
    func rolloverTodayIfNeeded(now: Date = .now) -> Bool {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        guard let day = todayDataDay, !calendar.isDate(day, inSameDayAs: today) else { return false }

        todayDataDay = nil
        todaySteps = 0
        todayDistance = 0
        todayCalories = 0
        todayActiveMinutes = 0
        // 周数据里若已经有"今天"这根柱子，也要跟着归零（其余由 loadWeeklyData 重排）。
        updateTodayBarFromLiveValues(now: now)
        return true
    }

    // MARK: - 按天查询用户步数（含"是否读到"）

    /// 查询某一天用户实际步数。
    ///
    /// 口径：**nil 表示没读到数据**，0 是有效数据（用户那天确实几乎没动）。
    /// 伙伴的影子模式与"影子模式可选门槛"都依赖这个区分：
    /// 没读到 → 伙伴当天休息（目标 0）且允许数据到齐后重结算；读到 0 → 同样休息但不算"数据不足"。
    /// - Parameter day: 目标自然日（任意日期，不限于近 7 天）。
    func userSteps(on day: Date) -> Int? {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) {
            return authorizationDenied ? nil : todaySteps
        }
        return dailyRecord(for: day, calendar: calendar)?.steps
    }

    /// 用户昨天步数（口径同 `userSteps(on:)`：nil = 没读到记录）。
    ///
    /// 引导页与线路列表的「约 N 天」在没有近 7 天日均距离时用它做次优估算基准
    /// （见 `CompletionEstimator.dailyDistanceBasis`）；影子模式的伙伴强度也读同一天的步数。
    var yesterdaySteps: Int? {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
        return userSteps(on: yesterday)
    }

    /// 从每日缓存里取某一天的记录（同一天多条历史脏数据时取最早一条）。
    private func dailyRecord(for day: Date, calendar: Calendar) -> DailyStepRecord? {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        let descriptor = FetchDescriptor<DailyStepRecord>(
            predicate: #Predicate { record in
                record.date >= start && record.date < end
            },
            sortBy: [SortDescriptor(\.date)]
        )
        return (try? modelContext.fetch(descriptor))?.first
    }

    /// 补齐缺失的每日步数缓存。
    ///
    /// 影子模式结算需要 [结算锚点 − 1 天, 今天] 的缺口天数据，而锚点可能是很多天前，
    /// 因此这里**不设天数上限**：逐天查 HealthKit，能读到就写缓存（读不到就保持缺失，下次再试）。
    /// 只处理今天之前的日子：今天由实时值（todaySteps）代表，不写缓存。
    func loadDailyStepRecords(days: [Date]) async {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let missingDays = days
            .map { calendar.startOfDay(for: $0) }
            .filter { $0 < today && dailyRecord(for: $0, calendar: calendar) == nil }
        guard !missingDays.isEmpty else { return }

        for day in Set(missingDays).sorted() {
            guard let snapshot = await fetchDailySnapshot(for: day, calendar: calendar) else { continue }
            let daysAgo = calendar.dateComponents([.day], from: day, to: today).day ?? 0
            let isFinalized = daysAgo >= Self.dailyFinalizeThresholdDays
            upsertDailyRecord(date: day, snapshot: snapshot, cached: nil, isFinalized: isFinalized)
            // 落在近 7 天窗口里的日子同步给图表，避免"图表和结算读到不同的值"。
            if let index = weeklyData.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: day) }) {
                weeklyData[index] = DailyStepRecord(
                    date: day,
                    steps: snapshot.steps,
                    distance: snapshot.distance,
                    isFinalized: isFinalized
                )
            }
        }
        modelContext.saveAndLog()
    }

    // MARK: - 历史数据节流

    /// 按节流窗口刷新「近 7 天历史」与「7 天日均」。
    ///
    /// 增量同步会被健康数据的每次变化触发（去抖 600ms），但这两项变化很慢：
    /// 过去几天走了多少、7 天均值是多少，没必要每 0.6 秒重查 8 次 HealthKit。
    /// 跨天或手动刷新（force）时立即重查；否则只把"今天"这根柱子换成最新实时值（零查询）。
    private func refreshHistoryIfNeeded(force: Bool) async {
        let today = Calendar.current.startOfDay(for: .now)
        let dayChanged = lastWeeklyDay != today
        // 历史（过去几天）
        if force || dayChanged || shouldRefresh(lastHistoryRefreshAt, interval: Self.historyRefreshInterval) {
            await loadWeeklyData(forceRefresh: force)
            lastHistoryRefreshAt = .now
            lastWeeklyDay = today
        } else {
            updateTodayBarFromLiveValues()
        }
        // 7 天日均（「预计完成」的输入）
        if force || dayChanged || shouldRefresh(lastAverageRefreshAt, interval: Self.averageRefreshInterval) {
            await refreshRecentAverage()
            lastAverageRefreshAt = .now
        }
    }

    private func shouldRefresh(_ lastRefresh: Date?, interval: TimeInterval) -> Bool {
        guard let lastRefresh else { return true }
        return Date.now.timeIntervalSince(lastRefresh) >= interval
    }

    /// 只把「今天」这根柱子更新为最新实时值，不触发任何 HealthKit 查询。
    private func updateTodayBarFromLiveValues(now: Date = .now) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        guard let index = weeklyData.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: today) }) else { return }
        // 替换同一天不会打乱升序；今天的柱子始终来自实时值，不写缓存。
        weeklyData[index] = DailyStepRecord(date: today, steps: todaySteps, distance: todayDistance)
    }

    /// 查询最近 7 天（含今日，今日为实时值）的平均每日行进距离。
    ///
    /// 口径必须与首页「日均」保持一致：分子是最近 7 个自然日的距离合计，分母恒为 7。
    /// 这里曾用「已安装天数 + 1」当分母（新用户不被未使用的天数稀释），但 HealthKit 能读到
    /// 安装之前的历史数据，分子始终是满 7 天、分母却可能只有 1~6，于是日均被放大最多 7 倍，
    /// 「预计完成」严重偏乐观，还和首页显示的日均互相矛盾。
    private func refreshRecentAverage() async {
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: end)) else { return }
        do {
            let week = try await healthProvider.fetchTotal(from: start, to: end)
            // 近 7 天查询成功也说明授权可用：今天还没走路（今日查询读到 0）时，
            // 这是"授权已恢复"的另一条证据来源。
            markHealthAuthorizationAvailable()
            recentAvgDailyDistance = week.distance / Self.recentAverageDays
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
        let segments = sortedSegments
        // 本次跨过的节点区间 [start, end)：已抵达终点时 current.nextIndex 为 nil，
        // 区间右端取线路末尾（末节点即终点）。
        let start = previous.nextIndex ?? 0
        let end = current.nextIndex ?? segments.count
        let didFinishRoute = current.nextIndex == nil
        // 走完线路时，终点由"你走完了整条线路"横幅代表，不再重复入队一个普通节点庆祝。
        let lastCelebratedNodeIndex = didFinishRoute ? end - 1 : end
        if start < lastCelebratedNodeIndex {
            for index in start..<lastCelebratedNodeIndex where segments.indices.contains(index) {
                celebrationQueue.append(segments[index].node)
            }
        }
        if didFinishRoute, let routeName = currentRoute?.name {
            finishedRouteName = routeName
        }
    }

    private func describe(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
