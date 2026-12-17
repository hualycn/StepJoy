// 管理主标签、页面跳转、生命周期事件和弹层。
// 读取共享展示状态，业务操作统一交给 JourneySyncCoordinator。
// 由 ContentView 创建。

import SwiftUI
import Combine

struct RootTabView: View {
    let coordinator: JourneySyncCoordinator
    private var viewModel: MainViewModel { coordinator.viewModel }
    private var routes: [Route] { viewModel.journey.routes }

    @State private var selectedTab: Tab = .home
    @State private var showSideMenu = false
    @State private var selectedSheet: SideMenuSheet? = nil
    @State private var showSettings = false
    @State private var showCompanionPicker = false
    /// 首页「切换」直达线路列表，不必先跳到线路 Tab 再找入口
    @State private var showRoutePicker = false
    @State private var showOnboarding = false
    /// 一次性说明（切换线路 / 更换伙伴后伙伴从 0 出发），避免用户以为进度丢了。
    @State private var toastNotice: String? = nil
#if DEBUG
    /// 本地视觉排查入口（仅 DEBUG）：`simctl launch <bundle> -uiDebugScreen position`
    /// 直接跳到指定页面，便于截图核对渲染；不传参数时对正常流程零影响。
    @State private var debugPositionRoute: Route?
    @State private var debugCompanionKilometers: Double?
    /// 组件全形态预览（仅 DEBUG）：用于在没有真实桌面组件的情况下核对各 family 的渲染。
    @State private var debugWidgetPreview = false
#endif

    private var appState: AppState? { viewModel.state }
    private var currentRoute: Route? { coordinator.currentRoute }
    private var currentCompanion: Companion? { coordinator.currentCompanion }

    private var userDistance: Double {
        viewModel.journey.currentProgress?.totalDistance ?? 0
    }

    /// 首页「当前路段」（上一个已到达节点 → 下一个目标节点）：与线路页共用同一套分段计算，
    /// 保证两处的"起点 / 下一站"永远一致。
    private var currentSegment: SegmentDisplayItem? {
        RouteDisplayBuilder.segmentDisplay(
            nodes: viewModel.journey.displayModel?.nodes ?? [],
            result: viewModel.journey.progressResult,
            doneDistance: userDistance
        )
    }

    /// 用户昨天步数（影子模式的目标来源）：nil 表示**没读到**记录（区别于读到 0 步）。
    /// 影子模式读不到昨天记录时目标为 0（伙伴当天休息），并允许数据到齐后当天重结算一次。
    private var yesterdaySteps: Int? { viewModel.activity.yesterdaySteps }
    private var companionDistance: Double { coordinator.companionDistance }

    private func refreshAll() async {
        await coordinator.syncFromHealth(refreshWeeklyHistory: true, forceWidgetRefresh: true)
    }

    private func selectRoute(_ route: Route) {
        Task {
            guard currentRoute?.id != route.id else { return }
            await coordinator.switchRoute(to: route)
            if currentRoute?.id == route.id, currentCompanion != nil {
                toastNotice = "伙伴在「\(route.name)」从此刻开始陪你走"
            }
        }
    }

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
            finishedRouteName: viewModel.journey.celebrations.finishedRouteName,
            celebratedNode: viewModel.journey.celebrations.celebratedNode
        )
    }

    /// 通知相关的统一初始化：权限 + 每日定时提醒 + 久未运动滚动排期 + 久未打开检查。
    private func requestHealthAuthorization() async {
        if await coordinator.requestAuthorizationAgain() { return }
        guard viewModel.needsHealthGuidance, let url = URL(string: UIApplication.openSettingsURLString) else { return }
        await UIApplication.shared.open(url)
    }

#if DEBUG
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
            await coordinator.switchRoute(to: route)
            // 没有伙伴就先启用一个：否则首页旅程卡里的内环、路径条上的伙伴标记、
            // 伙伴台词这些"与伙伴相关"的渲染根本没法在截图里核对。
            if currentCompanion == nil, let type = CompanionType.allCases.first {
                coordinator.activateCompanion(
                    Companion(
                        name: type.displayName,
                        type: type,
                        personality: type.defaultPersonality,
                        mode: .fixed,
                        dailySteps: type.defaultDailySteps
                    )
                )
            }
            if let km = debugCompanionKilometers {
                coordinator.updatePosition(km * 1000)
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
                todaySteps: viewModel.activity.todaySteps,
                todayDistance: viewModel.activity.todayDistance,
                todayCalories: viewModel.activity.todayCalories,
                todayActiveMinutes: viewModel.activity.todayActiveMinutes,
                userTotalDistance: userDistance,
                nodes: viewModel.journey.displayModel?.nodes ?? [],
                weeklyData: viewModel.activity.weeklyData,
                companionDistance: companionDistance,
                onOpenMenu: { showSideMenu = true },
                onOpenRoutePicker: { showRoutePicker = true },
                // 下拉刷新：连同近 7 天历史一起重取（跨天滚动之外的强制刷新）
                onRefresh: { await refreshAll() },
                authorizationDenied: viewModel.needsHealthGuidance,
                todayDataFresh: viewModel.activity.hasFreshTodayData,
                isLoading: viewModel.isLoading,
                lastSyncAt: viewModel.activity.todayReadAt,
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
                companionDistance: companionDistance,
                companionPosition: coordinator.companionDisplay.virtualPosition,
                onRefresh: { await refreshAll() },
                onSelectRoute: selectRoute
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
                onUpdatePosition: coordinator.updatePosition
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
                routeSummaries: viewModel.journey.routeSummaries,
                installDate: appState?.installDate
            )
            .appAppearance()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(
                dailyStepGoal: appState?.dailyStepGoal ?? 6000,
                todaySteps: viewModel.activity.todaySteps,
                yesterdaySteps: yesterdaySteps,
                currentRouteName: currentRoute?.name,
                onGoalChange: coordinator.changeGoal,
                onResetProgress: { Task { await coordinator.resetCurrentRouteProgress() } },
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
                    let active = coordinator.activateCompanion(companion)
                    if let route = currentRoute {
                        // 换形象只是换"皮"：线路运动数据只有一份、所有形象共用，说清楚避免用户以为进度被重置。
                        toastNotice = previous == nil
                            ? "\(active.name)在「\(route.name)」从起点出发"
                            : "\(active.name)来陪你继续走，线路进度不变"
                    }
                    coordinator.refreshWidgets(force: true)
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
                routeSummaries: viewModel.journey.routeSummaries,
                averageDailyDistance: viewModel.activity.recentAvgDailyDistance,
                yesterdaySteps: yesterdaySteps
            ) { route in
                showRoutePicker = false
                selectRoute(route)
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
            if let event = viewModel.overtakeEvent, let companion = currentCompanion {
                OvertakeOverlay(
                    companion: companion,
                    type: event.type,
                    onDismiss: { viewModel.overtakeEvent = nil }
                )
            }
        }
        .overlay(alignment: .top) {
            // 超越特效是全屏遮罩，此时不再叠加里程碑横幅，避免两个庆祝互相打断。
            if viewModel.overtakeEvent == nil, let milestone = milestoneBanner {
                MilestoneBanner(
                    title: milestone.title,
                    subject: milestone.subject,
                    emoji: milestone.emoji,
                    isMajor: milestone.isMajor,
                    onDismiss: { viewModel.journey.celebrations.clearCelebration() }
                )
                // 队列里换下一条时必须是全新的视图实例，否则会沿用上一条横幅的 @State
                // 与已完成的自动消失任务，导致第二条横幅永远不消失。
                .id(milestone.id)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottom) {
            // 超越特效是全屏遮罩，此时不叠加提示，避免两个反馈互相打断。
            if let notice = toastNotice, viewModel.overtakeEvent == nil {
                ToastBanner(icon: "pawprint.fill", text: notice) {
                    toastNotice = nil
                }
                .id(notice)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task {
            await coordinator.loadAll()
#if DEBUG
            if await startDebugScreenIfNeeded() { return }
#endif
            showOnboarding = !viewModel.hasCompletedOnboarding
            if !showOnboarding { coordinator.scheduleNotifications() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            guard viewModel.hasCompletedOnboarding else { return }
            Task {
                await coordinator.syncFromHealth(forceWidgetRefresh: true)
                coordinator.scheduleNotifications()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            guard viewModel.hasCompletedOnboarding else { return }
            Task { await refreshAll() }
        }
        .onOpenURL(perform: handleDeepLink)
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingFlow(
                routes: routes,
                yesterdaySteps: yesterdaySteps,
                averageDailyDistance: viewModel.activity.recentAvgDailyDistance,
                onRequestHealthAuthorization: {
                    await coordinator.requestHealthAuthorization()
                    await coordinator.syncFromHealth()
                },
                onComplete: { route, companion in
                    Task {
                        await coordinator.completeOnboarding(route: route, companion: companion)
                        guard viewModel.hasCompletedOnboarding else {
                            toastNotice = viewModel.errorMessage
                            return
                        }
                        showOnboarding = false
                        coordinator.scheduleNotifications()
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
