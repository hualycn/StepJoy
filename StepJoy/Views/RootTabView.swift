//
//  RootTabView.swift
//  StepJoy
//
//  职责：底部 Tab 根容器（首页 / 线路 / 伙伴），管理全局状态和页面切换，
//       持有 MainViewModel 负责 HealthKit 数据同步，只做事件转发（业务在 CompanionProgressService）。
//       同步后的收尾（伙伴跨天 / 超越检测 / 节点到达 / 久未运动提醒）统一走 runPostSyncTasks()，
//       启动、回前台、下拉刷新、引导结束都复用这一条路径，避免"数字刷新了、日记和提醒没跟上"。
//  依赖：HomeTab、RouteTab、CompanionTab、SettingsView、SideMenu、MainViewModel、CompanionProgressService、NotificationScheduler。
//  被谁使用：ContentView。
//

import SwiftUI
import SwiftData

struct RootTabView: View {
    let viewModel: MainViewModel
    let companionService: CompanionProgressService
    @Environment(\.modelContext) private var modelContext
    @Query private var appStates: [AppState]
    @Query private var routes: [Route]
    @Query private var companionProgresses: [CompanionRouteProgress]
    @Query private var companions: [Companion]
    /// 全部线路进度：组件「换条线路走」的候选排序要用「最近走过的线路」。
    @Query private var routeProgresses: [RouteProgress]

    @State private var selectedTab: Tab = .home
    @State private var showSideMenu = false
    @State private var selectedSheet: SideMenuSheet? = nil
    @State private var showSettings = false
    @State private var showCompanionPicker = false
    /// 首页「切换」直达线路列表，不必先跳到线路 Tab 再找入口
    @State private var showRoutePicker = false
    @State private var showOnboarding = false
    @State private var overtakeEvent: OvertakeEvent? = nil
    /// 一次性说明（切换线路 / 更换伙伴后伙伴从 0 出发），避免用户以为进度丢了。
    @State private var toastNotice: String? = nil
    /// 最近一次已按步数校正提醒的步数值：避免走路时每次同步都重复增删排期。
    @State private var lastReconciledSteps = -1
#if DEBUG
    /// 本地视觉排查入口（仅 DEBUG）：`simctl launch <bundle> -uiDebugScreen position`
    /// 直接跳到指定页面，便于截图核对渲染；不传参数时对正常流程零影响。
    @State private var debugPositionRoute: Route?
    @State private var debugCompanionKilometers: Double?
    /// 组件全形态预览（仅 DEBUG）：用于在没有真实桌面组件的情况下核对各 family 的渲染。
    @State private var debugWidgetPreview = false
#endif

    private var appState: AppState? { appStates.first }
    private var currentRoute: Route? { viewModel.currentRoute }
    /// 当前伙伴：优先取全局状态记录的激活伙伴；指针丢失时回退到标记为激活的伙伴。
    private var currentCompanion: Companion? {
        appState?.currentCompanion ?? companions.first { $0.isActive }
    }

    /// 用户在当前线路的累计距离（从 MainViewModel 的 currentProgress 获取）
    private var userDistance: Double {
        viewModel.currentProgress?.totalDistance ?? 0
    }

    /// 首页「当前路段」（上一个已到达节点 → 下一个目标节点）：与线路页共用同一套分段计算，
    /// 保证两处的"起点 / 下一站"永远一致。
    private var currentSegment: SegmentDisplayItem? {
        RouteDisplayBuilder.segmentDisplay(
            nodes: viewModel.displayModel?.nodes ?? [],
            result: viewModel.progressResult,
            doneDistance: userDistance
        )
    }

    /// 用户昨天步数（影子模式的目标来源）：nil 表示**没读到**记录（区别于读到 0 步）。
    /// 影子模式读不到昨天记录时目标为 0（伙伴当天休息），并允许数据到齐后当天重结算一次。
    private var yesterdaySteps: Int? {
        userSteps(on: Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now)
    }

    /// 查询某一天的用户步数：nil 表示没读到数据（读到 0 步会返回 0，不要当成无数据）。
    private func userSteps(on day: Date) -> Int? {
        viewModel.userSteps(on: day)
    }

    /// 伙伴在当前线路的历史累计进度
    private var currentCompanionProgress: CompanionRouteProgress? {
        guard let companion = currentCompanion, let route = currentRoute else { return nil }
        return companionProgresses.first { $0.companion.id == companion.id && $0.route.id == route.id }
    }

    /// 伙伴在界面上的派生值（距离 / 虚拟坐标），计算逻辑见 CompanionDisplay。
    private var companionDisplay: CompanionDisplay {
        CompanionDisplay(
            route: currentRoute,
            routeCoordinates: viewModel.routeCoordinates,
            routeNodeDistances: viewModel.routeNodeDistances,
            progress: currentCompanionProgress,
            service: companionService
        )
    }

    /// 伙伴当前位置（结算落库的位置）
    private var companionDistance: Double { companionDisplay.distance }

    /// 伙伴在线路上的虚拟坐标（供地图标记显示）
    private var companionVirtualPosition: (latitude: Double, longitude: Double)? {
        companionDisplay.virtualPosition
    }

    // MARK: - 事件转发（业务逻辑在 CompanionProgressService）

    /// 伙伴进度结算（跨天结清 + 今日重算取差）。启动、回前台、下拉刷新、步数变化、改目标都会走这里。
    ///
    /// settle 幂等：重复调用只把"该结算却没结算"的差额补上，不会重复累加。
    private func settleCompanionProgress() {
        guard let companion = currentCompanion, let route = currentRoute else { return }
        companionService.settle(
            context: modelContext,
            companion: companion,
            route: route,
            userStepsForDay: { day in self.userSteps(on: day) }
        )
    }

    /// 影子模式结算前，先把 [结算锚点 − 1 天, 今天] 的缺口天用户步数补齐（天数不设上限）。
    ///
    /// 为什么要先补数：结算需要按"每一天的前一天步数"逐日结清历史段，
    /// 而缓存的近 7 天窗口覆盖不到很久没打开 App 的情况；缺口天读不到就按 0（当天休息）计。
    private func prepareCompanionStepDataIfNeeded() async {
        guard let companion = currentCompanion, companion.mode == .shadow, let route = currentRoute else { return }
        let calendar = Calendar.current
        let progress = companionService.progress(companion: companion, route: route, context: modelContext)
        let anchor = progress?.settledAt ?? progress?.updatedAt ?? .now
        guard var day = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: anchor)) else { return }
        let lastDay = calendar.startOfDay(for: .now)

        var days: [Date] = []
        while day <= lastDay {
            days.append(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        await viewModel.loadDailyStepRecords(days: days)
    }

    /// 检测超越事件并生成日记（数据同步后调用），发生超越时触发特效。
    /// - Returns: 本次是否产生了新的超越事件（用于决定要不要立刻刷新桌面组件）。
    @discardableResult
    private func detectOvertakeAndGenerateDiary() -> Bool {
        guard let companion = currentCompanion, let route = currentRoute else { return false }
        if let event = companionService.detectOvertakeAndGenerateDiary(
            context: modelContext,
            companion: companion,
            route: route,
            userDistance: userDistance,
            companionDistance: companionDistance
        ) {
            overtakeEvent = event
            return true
        }
        return false
    }

    /// 伙伴节点进度检查（数据同步后调用）：跨过新节点或抵达终点时生成日记与提醒。
    private func checkCompanionNodeProgress() {
        guard let companion = currentCompanion, let route = currentRoute else { return }
        companionService.checkNodeProgress(
            context: modelContext,
            companion: companion,
            route: route,
            companionDistance: companionDistance
        )
    }

    /// 活动相关提醒的状态同步（按步数去重）：走过路就撤掉「久未运动」排期；达标就撤掉当晚的目标提醒。
    private func checkActivityNotifications() {
        guard viewModel.todaySteps != lastReconciledSteps else { return }
        lastReconciledSteps = viewModel.todaySteps
        reconcileNotificationsWithCurrentSteps()
    }

    /// 按当前已知步数校正提醒排期。排期之后必须调用一次（`scheduleNotifications` 先排后撤）。
    private func reconcileNotificationsWithCurrentSteps() {
        let scheduler = NotificationScheduler.shared
        scheduler.checkActivityNotifications(todaySteps: viewModel.todaySteps)
        scheduler.cancelTodayEveningGoalReminderIfMet(
            dailyStepGoal: appState?.dailyStepGoal ?? 6000,
            todaySteps: viewModel.todaySteps
        )
    }

    /// 数据同步后的统一收尾：影子补数 → 伙伴结算 → 节点到达 → 超越检测/日记 → 久未运动提醒。
    ///
    /// 启动、回前台、下拉刷新、引导结束、今日步数变化都必须走这一条路径。之前下拉刷新只调用了
    /// `viewModel.refreshAll()`，导致"刷新后数字变了、日记和提醒却滞后到下次回前台"。
    ///
    /// 顺序很重要：节点与超越判定都必须基于**结算后**的位置，
    /// 否则会出现"位置已经越过节点/已经反超，事件却按旧位置判定"的错位。
    private func runPostSyncTasks() async {
        await prepareCompanionStepDataIfNeeded()
        settleCompanionProgress()
        checkCompanionNodeProgress()
        let hadOvertake = detectOvertakeAndGenerateDiary()
        checkActivityNotifications()
        // 桌面组件快照：日常同步走节流，里程碑（刚到节点 / 走完整条线路 / 被超越）立即刷新。
        let isMilestone = hadOvertake || viewModel.celebratedNode != nil || viewModel.finishedRouteName != nil
        refreshWidgets(force: isMilestone)
    }

    /// 下拉刷新：同步健康数据 + 补齐同步后的伙伴/提醒流程。
    private func refreshAll() async {
        await viewModel.refreshAll()
        await runPostSyncTasks()
    }

    /// 切换线路前：先把伙伴在当前线路上的进度结算到当下（切走即冻结，走开的时间不补）。
    private func freezeCompanionProgress() {
        settleCompanionProgress()
    }

    /// 切换线路后的统一收尾：为新线路建立/恢复伙伴的切入时刻（settledAt = now）。
    private func handleRouteSwitched(to route: Route) {
        companionService.start(companion: currentCompanion, route: route, context: modelContext)
        refreshWidgets(force: true)
        if currentCompanion != nil {
            toastNotice = "伙伴在「\(route.name)」从此刻开始陪你走"
        }
    }

    // MARK: - 桌面组件快照

    /// 组装组件快照输入。取值口径与页面展示完全一致（线路进度来自 MainViewModel，
    /// 步数与周数据同源），不在组件侧另算一套。
    private func widgetSnapshotInput(now: Date = .now) -> WidgetSnapshotBuilder.Input {
        WidgetSnapshotBuilder.Input(
            now: now,
            isAuthorized: !viewModel.authorizationDenied,
            dailyStepGoal: appState?.dailyStepGoal ?? 6000,
            todaySteps: viewModel.todaySteps,
            todayDistance: viewModel.todayDistance,
            todayCalories: viewModel.todayCalories,
            todayActiveMinutes: viewModel.todayActiveMinutes,
            route: currentRoute,
            userDistance: userDistance,
            progressResult: viewModel.progressResult,
            nodes: viewModel.displayModel?.nodes ?? [],
            weekly: viewModel.weeklyData,
            recentAverageDailyDistance: viewModel.recentAvgDailyDistance,
            companion: currentCompanion,
            companionDistance: companionDistance,
            companionDialogue: companionDialogueText(),
            routes: routes,
            routeSummaries: viewModel.routeSummaries,
            walkedRouteUpdatedAt: walkedRouteUpdatedAt()
        )
    }

    /// 走过（累计距离 > 0）的线路 → 最近更新时间：入口给组件挑「最近走过」的候选线路。
    private func walkedRouteUpdatedAt() -> [UUID: Date] {
        routeProgresses
            .filter { $0.totalDistance > 0 }
            .reduce(into: [:]) { result, progress in
                let id = progress.route.id
                // 同一线路存在多条脏记录时取最新的一条（与 MainViewModel 的去重取向一致）。
                if let existing = result[id], existing >= progress.updatedAt { return }
                result[id] = progress.updatedAt
            }
    }

    /// 组件里的伙伴台词：复用首页同一套引擎。引擎按「性格 + 场景 + 自然日」稳定选词，
    /// 因此组件不会每次刷新就换一句话。
    private func companionDialogueText() -> String? {
        guard let companion = currentCompanion else { return nil }
        return CompanionDialogueEngine().dialogueForPosition(
            userDistance: userDistance,
            companionDistance: companionDistance,
            companion: companion
        )
    }

    /// 写入组件快照并按需触发 WidgetKit 刷新（节流规则见 WidgetRefresher）。
    private func refreshWidgets(force: Bool = false) {
        WidgetRefresher.update(widgetSnapshotInput(), force: force)
    }

    // MARK: - 深链路由

    /// 处理组件与说明页的深链。
    ///
    /// 支持：`stepjoy://today`、`//journey`、`//routes/picker`、`//companion`、
    /// `//companion/diary`、`//settings/goal`、`//widgets`。
    /// 线路页与伙伴页只需切 Tab——它们展示的就是"当前线路 / 当前伙伴"，没有第二层需要定位。
    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "stepjoy" else { return }
        let host = url.host() ?? ""
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let target = path.isEmpty ? host : "\(host)/\(path)"

        switch target {
        case "today":
            selectedTab = .home
        case "journey":
            selectedTab = .route
        case "companion", "companion/diary":
            selectedTab = .companion
        case "routes/picker":
            selectedTab = .home
            showRoutePicker = true
        case "settings/goal":
            showSettings = true
        case "widgets":
            selectedSheet = .widgets
        default:
            break
        }
    }

    /// 顶部里程碑横幅的内容（计算逻辑见 MilestoneBannerContent）。
    private var milestoneBanner: MilestoneBannerContent? {
        MilestoneBannerContent.make(
            finishedRouteName: viewModel.finishedRouteName,
            celebratedNode: viewModel.celebratedNode
        )
    }

    /// 通知相关的统一初始化：权限 + 每日定时提醒 + 久未运动滚动排期 + 久未打开检查。
    private func scheduleNotifications() {
        NotificationScheduler.shared.requestAuthorization()
        NotificationScheduler.shared.scheduleDailyNotifications(dailyStepGoal: appState?.dailyStepGoal ?? 6000)
        // 「久未运动」提醒按天滚动排期：只在"看起来不活跃"时排今天起的 7 天，
        // 当天走过路就立刻撤掉（见 checkActivityNotifications），避免误报。
        NotificationScheduler.shared.scheduleNoExerciseReminders(
            todaySteps: viewModel.todaySteps,
            yesterdaySteps: yesterdaySteps
        )
        NotificationScheduler.shared.checkLongTimeNoOpen()
        // 排期是"先排后撤"：刚排好的晚间提醒里，如果今天其实已达标，要立刻收掉，
        // 否则启动瞬间就会给已达标的用户留下一条 20:00 的误报提醒。
        reconcileNotificationsWithCurrentSteps()
    }

    /// 重新申请健康数据授权：系统仍可弹窗时直接触发；已回应过则引导用户前往系统设置手动开启。
    private func requestHealthAuthorization() async {
        if await viewModel.requestAuthorizationAgain() { return }
        // 系统已无法再次弹窗（用户此前回应过）：先同步探测一次——用户很可能刚在
        // 「设置 → 隐私与安全性 → 健康」或「健康」App 里把权限打开，直接恢复即可，
        // 不必再把人送到设置页（健康权限也不在「步里」的 App 设置页里）。
        await viewModel.syncFromHealth()
        guard viewModel.authorizationDenied else { return }
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        _ = await UIApplication.shared.open(url)
    }

    /// 记录"引导已完成"并落库：用户中途杀掉 App 后，下次启动不会再被引导拦住，
    /// 也不会出现"没走过引导、却直接进主界面且 currentRoute 为 nil"的状态。
    private func markOnboardingCompleted() {
        let state = appState ?? (try? modelContext.fetch(FetchDescriptor<AppState>()))?.first
        guard let state else { return }
        state.hasCompletedOnboarding = true
        modelContext.saveAndLog()
    }

    /// 启用伙伴（业务逻辑在 CompanionProgressService.activate）。
    /// - Returns: 最终生效的伙伴实例（复用已有伙伴时为原有实例）。
    @discardableResult
    private func activateCompanion(_ candidate: Companion) -> Companion {
        companionService.activate(
            candidate: candidate,
            existingCompanions: companions,
            appState: appState,
            context: modelContext,
            route: currentRoute,
            userStepsForDay: { day in self.userSteps(on: day) }
        )
    }

#if DEBUG
    /// 本地视觉排查：`-uiDebugScreen position|route|home|settings [-companionKm 800]`
    /// 会用真实数据打开对应页面，便于截图核对渲染。仅 DEBUG 编译，且必须显式传参才生效。
    /// - Returns: true 表示已接管启动流程，跳过后续同步与提醒初始化。
    private func startDebugScreenIfNeeded() async -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-uiDebugScreen"),
              arguments.indices.contains(index + 1) else { return false }
        let screen = arguments[index + 1]

        showOnboarding = false
        if let kmIndex = arguments.firstIndex(of: "-companionKm"), arguments.indices.contains(kmIndex + 1) {
            debugCompanionKilometers = Double(arguments[kmIndex + 1])
        }

        // 固定用最长线路，便于复现"长线路上刻度被压扁"的场景。
        if let route = routes.first(where: { $0.name.contains("川藏") }) ?? routes.first {
            await viewModel.switchRoute(to: route)
            // 没有伙伴就先启用一个：否则首页旅程卡里的内环、路径条上的伙伴标记、
            // 伙伴台词这些"与伙伴相关"的渲染根本没法在截图里核对。
            if currentCompanion == nil, let type = CompanionType.allCases.first {
                activateCompanion(
                    Companion(
                        name: type.displayName,
                        type: type,
                        personality: type.defaultPersonality,
                        mode: .fixed,
                        dailySteps: type.defaultDailySteps
                    )
                )
            }
            if let companion = currentCompanion {
                companionService.start(companion: companion, route: route, context: modelContext)
                if let km = debugCompanionKilometers {
                    companionService.updatePosition(
                        context: modelContext,
                        companion: companion,
                        route: route,
                        displayDistance: km * 1000
                    )
                }
            }
            switch screen {
            case "position":
                selectedTab = .companion
                debugPositionRoute = route
            case "route":
                selectedTab = .route
            case "settings":
                selectedTab = .home
                showSettings = true
            case "picker":
                // 线路选择页：用于核对搜索/筛选/分组收缩的版式。
                selectedTab = .home
                showRoutePicker = true
            case "widgets":
                // 组件说明页：用于核对配图与说明文案的版式。
                selectedTab = .home
                selectedSheet = .widgets
            case "widgetPreview":
                // 组件全形态预览：用共享组件视图平铺所有 family，便于截图核对。
                selectedTab = .home
                debugWidgetPreview = true
            default:
                selectedTab = .home
            }
        }
        return true
    }
#endif

    enum Tab: String, CaseIterable {
        case home
        case route
        case companion

        var title: String {
            switch self {
            case .home: return "首页"
            case .route: return "线路"
            case .companion: return "伙伴"
            }
        }

        var icon: String {
            switch self {
            case .home: return "house.fill"
            case .route: return "map.fill"
            case .companion: return "pawprint.fill"
            }
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeTab(
                route: currentRoute,
                segment: currentSegment,
                companion: currentCompanion,
                dailyStepGoal: appState?.dailyStepGoal ?? 6000,
                todaySteps: viewModel.todaySteps,
                todayDistance: viewModel.todayDistance,
                todayCalories: viewModel.todayCalories,
                todayActiveMinutes: viewModel.todayActiveMinutes,
                userTotalDistance: userDistance,
                nodes: viewModel.displayModel?.nodes ?? [],
                weeklyData: viewModel.weeklyData,
                companionDistance: companionDistance,
                onOpenMenu: { showSideMenu = true },
                onOpenRoutePicker: { showRoutePicker = true },
                // 下拉刷新：连同近 7 天历史一起重取（跨天滚动之外的强制刷新）
                onRefresh: { await refreshAll() },
                authorizationDenied: viewModel.authorizationDenied,
                todayDataFresh: viewModel.hasFreshTodayData,
                isLoading: viewModel.isLoading,
                lastSyncAt: viewModel.lastSyncAt,
                errorMessage: viewModel.errorMessage,
                onRequestAuthorization: { Task { await requestHealthAuthorization() } },
                onOpenSettings: { showSettings = true }
            )
            .tabItem {
                Label(Tab.home.title, systemImage: Tab.home.icon)
            }
            .tag(Tab.home)

            RouteTab(
                viewModel: viewModel,
                routes: routes,
                companion: currentCompanion,
                companionProgresses: companionProgresses,
                companionDistance: companionDistance,
                companionPosition: companionVirtualPosition,
                onRefresh: { await refreshAll() },
                onSelectRoute: { route in
                    Task {
                        // 切走前先结算旧线路（冻结），切完再为新线路写入切入时刻。
                        freezeCompanionProgress()
                        await viewModel.switchRoute(to: route)
                        handleRouteSwitched(to: route)
                    }
                }
            )
            .tabItem {
                Label(Tab.route.title, systemImage: Tab.route.icon)
            }
            .tag(Tab.route)

            CompanionTab(
                companion: currentCompanion,
                route: currentRoute,
                userDistance: userDistance,
                companionDistance: companionDistance,
                onOpenPicker: { showCompanionPicker = true },
                onUpdatePosition: { displayDistance in
                    guard let companion = currentCompanion, let route = currentRoute else { return }
                    companionService.updatePosition(
                        context: modelContext,
                        companion: companion,
                        route: route,
                        displayDistance: displayDistance,
                        userStepsForDay: { day in self.userSteps(on: day) }
                    )
                    refreshWidgets(force: true)
                }
            )
            .tabItem {
                Label(Tab.companion.title, systemImage: Tab.companion.icon)
            }
            .tag(Tab.companion)
        }
        // Tab 选中态用加深橙：亮橙在白底上对比度不足，选中项需要更清晰。
        .tint(Color.themeAccentText)
        // 内容类页面统一用 sheet：自带下滑关闭手势与拖拽指示，避免"找不到返回入口"。
        .sheet(isPresented: $showSideMenu) {
            SideMenuListView(
                onSelectSheet: { sheet in
                    selectedSheet = sheet
                    showSideMenu = false
                },
                onOpenSettings: {
                    showSettings = true
                    showSideMenu = false
                },
                onDismiss: { showSideMenu = false }
            )
            .appAppearance()
        }
        .sheet(item: $selectedSheet) { sheet in
            // 我的旅程需要线路进度与安装日期；其余内容页忽略这些参数。
            SideMenuSheetView(
                sheet: sheet,
                routes: routes,
                routeSummaries: viewModel.routeSummaries,
                installDate: appState?.installDate
            )
            .appAppearance()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(
                dailyStepGoal: appState?.dailyStepGoal ?? 6000,
                todaySteps: viewModel.todaySteps,
                yesterdaySteps: yesterdaySteps,
                currentRouteName: currentRoute?.name,
                onGoalChange: { goal in
                    appState?.dailyStepGoal = goal
                    modelContext.saveAndLog()
                    // 晚间目标提醒的文案里带着目标值，改目标后必须重排，否则会一直说旧目标。
                    NotificationScheduler.shared.scheduleDailyNotifications(dailyStepGoal: goal)
                    // 目标调低到"今天已完成"时，当天那条提醒要立刻收掉。
                    NotificationScheduler.shared.cancelTodayEveningGoalReminderIfMet(
                        dailyStepGoal: goal,
                        todaySteps: viewModel.todaySteps
                    )
                    refreshWidgets(force: true)
                },
                onResetProgress: {
                    viewModel.resetCurrentRouteProgress()
                    refreshWidgets(force: true)
                },
                onDismiss: { showSettings = false }
            )
            .appAppearance()
        }
        .sheet(isPresented: $showCompanionPicker) {
            CompanionPickerSheet(
                initial: currentCompanion,
                yesterdaySteps: yesterdaySteps,
                onSelect: { companion in
                    let previous = currentCompanion
                    // activate 内部先按旧目标结算、再写入新目标；
                    // 换形象只是换"皮"：同一条线路的运动数据只有一份，换形象不改数据、也不从起点重新出发。
                    let active = activateCompanion(companion)
                    if let route = currentRoute {
                        // 换形象只是换"皮"：线路运动数据只有一份、所有形象共用，说清楚避免用户以为进度被重置。
                        toastNotice = previous == nil
                            ? "\(active.name)在「\(route.name)」从起点出发"
                            : "\(active.name)来陪你继续走，线路进度不变"
                    }
                    refreshWidgets(force: true)
                    showCompanionPicker = false
                },
                onCancel: { showCompanionPicker = false }
            )
            .appAppearance()
        }
        .sheet(isPresented: $showRoutePicker) {
            RouteListSheet(
                routes: routes,
                currentRoute: currentRoute,
                routeSummaries: viewModel.routeSummaries,
                averageDailyDistance: viewModel.recentAvgDailyDistance,
                yesterdaySteps: yesterdaySteps
            ) { route in
                showRoutePicker = false
                Task {
                    freezeCompanionProgress()
                    await viewModel.switchRoute(to: route)
                    handleRouteSwitched(to: route)
                }
            }
            .appAppearance()
        }
#if DEBUG
        .sheet(item: $debugPositionRoute) { route in
            CompanionPositionSheet(
                route: route,
                currentDistance: (debugCompanionKilometers.map { $0 * 1000 }) ?? companionDistance,
                userDistance: userDistance,
                onConfirm: { _ in debugPositionRoute = nil },
                onCancel: { debugPositionRoute = nil }
            )
            .appAppearance()
        }
#endif
        .overlay {
            if let event = overtakeEvent, let companion = currentCompanion {
                OvertakeOverlay(
                    companion: companion,
                    type: event.type,
                    onDismiss: { overtakeEvent = nil }
                )
            }
        }
        .overlay(alignment: .top) {
            // 超越特效是全屏遮罩，此时不再叠加里程碑横幅，避免两个庆祝互相打断。
            if overtakeEvent == nil, let milestone = milestoneBanner {
                MilestoneBanner(
                    title: milestone.title,
                    subject: milestone.subject,
                    emoji: milestone.emoji,
                    isMajor: milestone.isMajor,
                    onDismiss: { viewModel.clearCelebration() }
                )
                // 队列里换下一条时必须是全新的视图实例，否则会沿用上一条横幅的 @State
                // 与已完成的自动消失任务，导致第二条横幅永远不消失。
                .id(milestone.id)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottom) {
            // 超越特效是全屏遮罩，此时不叠加提示，避免两个反馈互相打断。
            if let notice = toastNotice, overtakeEvent == nil {
                ToastBanner(icon: "pawprint.fill", text: notice) {
                    toastNotice = nil
                }
                .id(notice)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            // 引导未完成就展示：首次安装（还没有 AppState）与"引导中被杀"（有 AppState 但标记为
            // 未完成）都走这条路径。AppState 只在 SwiftDataProgressStore.loadState() 里创建，
            // 避免两处创建点相互竞争产生重复记录。
            if appState?.hasCompletedOnboarding != true {
                showOnboarding = true
            }
            Task {
                await viewModel.loadAll()
#if DEBUG
                if await startDebugScreenIfNeeded() { return }
#endif
                // 首启/引导未完成时，同步与提醒排期统一交给引导结束后的收尾，
                // 避免用户还在看引导就被系统授权弹窗与提醒打断。
                guard !viewModel.isFirstLaunch, viewModel.hasCompletedOnboarding else { return }
                await viewModel.syncFromHealth()
                await runPostSyncTasks()
                scheduleNotifications()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            Task {
                // 回到前台也算"打开过"：只刷新时间戳、不做「好久不见」判断
                //（用户已经在用 App 了，此时提醒反而突兀）。
                NotificationScheduler.shared.recordOpenDate()
                await viewModel.syncFromHealth()
                await runPostSyncTasks()
                // 「久未运动」提醒按天滚动排期，回前台时补排未来几天，避免提醒断档。
                NotificationScheduler.shared.scheduleNoExerciseReminders(
                    todaySteps: viewModel.todaySteps,
                    yesterdaySteps: yesterdaySteps
                )
            }
        }
        // 自然日切换：App 整夜留在前台时没有任何事件会触发同步，
        // 昨日残留就会一直挂在"今日步数"上。这里在跨天瞬间复位并重取一次
        //（回前台路径由上面的 willEnterForeground 覆盖）。
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            Task { await refreshAll() }
        }
        // 组件与说明页的深链（stepjoy://…）：点桌面组件、锁屏组件都会走到这里。
        .onOpenURL { url in
            handleDeepLink(url)
        }
        // 今日步数变化（HealthKit 监听触发）时立刻重算伙伴进度并校正提醒：走到目标就收掉当晚那条，
        // 不必等到下次回前台/下拉刷新（settle 幂等，不会重复累加）。
        .onChange(of: viewModel.todaySteps) { _, _ in
            Task { await runPostSyncTasks() }
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingFlow(
                routes: routes,
                yesterdaySteps: yesterdaySteps,
                averageDailyDistance: viewModel.recentAvgDailyDistance,
                onRequestHealthAuthorization: {
                    await viewModel.requestHealthAuthorization()
                    await viewModel.syncFromHealth()
                },
                onComplete: { route, companion in
                    let active = companion.map { activateCompanion($0) }
                    if let route {
                        Task {
                            await viewModel.switchRoute(to: route)
                            companionService.start(companion: active, route: route, context: modelContext)
                        }
                    }
                    markOnboardingCompleted()
                    showOnboarding = false
                    // 引导结束后统一补一次同步与提醒检查（用户未选线路时同样需要）。
                    Task {
                        // 用户选择"暂不授权"时不再弹系统框（授权请求只在引导那一步或首页「去授权」里发生）。
                        await viewModel.syncFromHealth()
                        await runPostSyncTasks()
                        // 引导刚结束：用户第一次可能立刻去加组件，这里强制写一次快照。
                        refreshWidgets(force: true)
                        scheduleNotifications()
                    }
                }
            )
            .appAppearance()
        }
        // 注意：这个 fullScreenCover 必须放在最后——同一个视图链上挂多个同类 presentation 时，
        // 只有最后挂载的那个稳定生效（放在引导封面之前会被它顶掉）。
#if DEBUG
        .fullScreenCover(isPresented: $debugWidgetPreview) {
            WidgetDebugPreviewView()
        }
#endif
    }
}
