//
//  RootTabView.swift
//  StepJoy
//
//  职责：底部 Tab 根容器（首页 / 线路 / 伙伴），管理全局状态和页面切换，
//       持有 MainViewModel 负责 HealthKit 数据同步，只做事件转发（业务在 CompanionProgressService）。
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
    @Query private var overtakeEvents: [OvertakeEvent]
    @Query private var companionProgresses: [CompanionRouteProgress]
    @Query private var companions: [Companion]

    @State private var selectedTab: Tab = .home
    @State private var showSideMenu = false
    @State private var selectedSheet: SideMenuSheet? = nil
    @State private var showSettings = false
    @State private var showCompanionPicker = false
    /// 首页「切换」直达线路列表，不必先跳到线路 Tab 再找入口
    @State private var showRoutePicker = false
    @State private var showOnboarding = false
    @State private var overtakeEvent: OvertakeEvent? = nil
#if DEBUG
    /// 本地视觉排查入口（仅 DEBUG）：`simctl launch <bundle> -uiDebugScreen position`
    /// 直接跳到指定页面，便于截图核对渲染；不传参数时对正常流程零影响。
    @State private var debugPositionRoute: Route?
    @State private var debugCompanionKilometers: Double?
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

    /// 用户昨天步数（影子模式目标），取周数据倒数第二天；数据不足时为 nil。
    private var userYesterdaySteps: Int? {
        guard viewModel.weeklyData.count >= 2 else { return nil }
        return viewModel.weeklyData[viewModel.weeklyData.count - 2].steps
    }

    /// 伙伴在当前线路的历史累计进度
    private var currentCompanionProgress: CompanionRouteProgress? {
        guard let companion = currentCompanion, let route = currentRoute else { return nil }
        return companionProgresses.first { $0.companion.id == companion.id && $0.route.id == route.id }
    }

    /// 伙伴当前距离（历史累计 + 今日渐进）
    private var companionDistance: Double {
        guard let companion = currentCompanion, let route = currentRoute else { return 0 }
        return companionService.currentDistance(
            for: companion,
            routeProgress: currentCompanionProgress,
            route: route,
            userYesterdaySteps: userYesterdaySteps
        )
    }

    /// 伙伴在线路上的虚拟坐标（供地图标记显示），未开始行进时为 nil。
    private var companionVirtualPosition: (latitude: Double, longitude: Double)? {
        let distance = companionDistance
        guard distance > 0 else { return nil }
        return RoutePositionCalculator.position(
            coordinates: viewModel.routeCoordinates,
            nodeDistances: viewModel.routeNodeDistances,
            distance: distance
        )
    }

    /// 当前线路的超越事件
    private var routeOvertakeEvents: [OvertakeEvent] {
        guard let companion = currentCompanion, let route = currentRoute else { return [] }
        return overtakeEvents.filter { $0.companion.id == companion.id && $0.route.id == route.id }
    }

    // MARK: - 事件转发（业务逻辑在 CompanionProgressService）

    /// 伙伴进度跨天累加（启动/回前台时调用）。
    private func runCompanionChecks() {
        guard let companion = currentCompanion, let route = currentRoute else { return }
        companionService.rolloverProgressIfNeeded(context: modelContext, companion: companion, route: route)
    }

    /// 检测超越事件并生成日记（数据同步后调用），发生超越时触发特效。
    private func detectOvertakeAndGenerateDiary() {
        guard let companion = currentCompanion, let route = currentRoute else { return }
        if let event = companionService.detectOvertakeAndGenerateDiary(
            context: modelContext,
            companion: companion,
            route: route,
            userDistance: userDistance,
            companionDistance: companionDistance,
            routeOvertakeEvents: routeOvertakeEvents
        ) {
            overtakeEvent = event
        }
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

    /// 久未运动提醒（当天 0 步且已过 12 点时提示一次）。
    private func checkActivityNotifications() {
        NotificationScheduler.shared.checkActivityNotifications(todaySteps: viewModel.todaySteps)
    }

    /// 重新申请健康数据授权：系统仍可弹窗时直接触发；已回应过则引导用户前往系统设置手动开启。
    private func requestHealthAuthorization() async {
        if await viewModel.requestAuthorizationAgain() { return }
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        _ = await UIApplication.shared.open(url)
    }

    /// 启用伙伴：同一形象的伙伴已存在时复用它（保留既有进度与旅行日记），只更新行进设置；
    /// 否则插入新伙伴。同时把其它伙伴标记为未激活，保证全局只有一个激活伙伴（Companion.isActive）。
    /// - Returns: 最终生效的伙伴实例（复用已有伙伴时为原有实例）。
    @discardableResult
    private func activateCompanion(_ candidate: Companion) -> Companion {
        let existing = companions.first { $0.type == candidate.type }
        if let existing {
            existing.personality = candidate.personality
            existing.mode = candidate.mode
            existing.dailySteps = candidate.dailySteps
        } else {
            modelContext.insert(candidate)
        }

        let target = existing ?? candidate
        for companion in companions where companion.id != target.id {
            companion.isActive = false
        }
        target.isActive = true
        appState?.currentCompanion = target
        modelContext.saveAndLog()
        return target
    }

    /// 伙伴在（新的）线路上起步：确保 (伙伴, 线路) 有独立的进度记录。
    /// 新建记录时以当下为起点，因此伙伴在这条线路上从 0 开始累计，不会带上别的线路的进度。
    private func startCompanion(on route: Route?, companion: Companion?) {
        guard let route, let companion else { return }
        companionService.ensureProgress(companion: companion, route: route, context: modelContext)
    }

#if DEBUG
    /// 本地视觉排查：`-uiDebugScreen position|route|home [-companionKm 800]`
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
            if let companion = currentCompanion {
                startCompanion(on: route, companion: companion)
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
                onRefresh: { await viewModel.refreshAll() },
                authorizationDenied: viewModel.authorizationDenied,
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
                onRefresh: { await viewModel.refreshAll() },
                onSelectRoute: { route in
                    Task {
                        await viewModel.switchRoute(to: route)
                        // 切换完成后再为伙伴建立该线路的起点（伙伴进度按线路独立，从 0 开始）。
                        startCompanion(on: route, companion: currentCompanion)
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
                userYesterdaySteps: userYesterdaySteps,
                companionDistance: companionDistance,
                onOpenPicker: { showCompanionPicker = true },
                onUpdatePosition: { displayDistance in
                    guard let companion = currentCompanion, let route = currentRoute else { return }
                    companionService.updatePosition(
                        context: modelContext,
                        companion: companion,
                        route: route,
                        displayDistance: displayDistance
                    )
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
        }
        .sheet(item: $selectedSheet) { sheet in
            // 我的旅程需要线路进度与安装日期；其余内容页忽略这些参数。
            SideMenuSheetView(
                sheet: sheet,
                routes: routes,
                routeSummaries: viewModel.routeSummaries,
                installDate: appState?.installDate
            )
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(
                dailyStepGoal: appState?.dailyStepGoal ?? 6000,
                onGoalChange: { goal in
                    appState?.dailyStepGoal = goal
                    modelContext.saveAndLog()
                },
                onDismiss: { showSettings = false }
            )
        }
        .sheet(isPresented: $showCompanionPicker) {
            CompanionPickerSheet(
                initial: currentCompanion,
                onSelect: { companion in
                    let active = activateCompanion(companion)
                    // 新伙伴在当前线路上同样从 0 起步（每种伙伴的线路进度各自独立）。
                    startCompanion(on: currentRoute, companion: active)
                    showCompanionPicker = false
                },
                onCancel: { showCompanionPicker = false }
            )
        }
        .sheet(isPresented: $showRoutePicker) {
            RouteListSheet(
                routes: routes,
                currentRoute: currentRoute,
                routeSummaries: viewModel.routeSummaries
            ) { route in
                showRoutePicker = false
                Task {
                    await viewModel.switchRoute(to: route)
                    startCompanion(on: route, companion: currentCompanion)
                }
            }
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
            // 超越特效是全屏遮罩，此时不再叠加节点横幅，避免两个庆祝互相打断。
            if overtakeEvent == nil, let node = viewModel.celebratedNode {
                NodeCelebrationBanner(
                    nodeName: node.name,
                    nodeEmoji: node.emoji,
                    onDismiss: { viewModel.clearCelebration() }
                )
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .onAppear {
            // 首次启动检查：插入全局状态并展示引导（首次安装不默认选线，游标从安装时刻起算）。
            let isFirst = appState == nil
            if isFirst {
                let state = AppState(installDate: .now, currentRoute: nil, lastSyncAt: .now)
                modelContext.insert(state)
                modelContext.saveAndLog()
                showOnboarding = true
            }
            // 首启：先只加载本地线路数据，系统授权弹窗留到引导里的"授权健康数据"步骤，
            // 避免用户还没看懂产品就先被系统弹窗拦住。
            Task {
                await viewModel.loadAll(requestHealthAuthorization: !isFirst)
#if DEBUG
                if await startDebugScreenIfNeeded() { return }
#endif
                guard !isFirst else { return }
                runCompanionChecks()
                await viewModel.syncFromHealth()
                detectOvertakeAndGenerateDiary()
                checkCompanionNodeProgress()
                checkActivityNotifications()
                // 初始化通知
                NotificationScheduler.shared.requestAuthorization()
                NotificationScheduler.shared.scheduleDailyNotifications(dailyStepGoal: appState?.dailyStepGoal ?? 6000)
                NotificationScheduler.shared.checkLongTimeNoOpen()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            Task {
                runCompanionChecks()
                await viewModel.syncFromHealth()
                detectOvertakeAndGenerateDiary()
                checkCompanionNodeProgress()
                checkActivityNotifications()
            }
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingFlow(
                routes: routes,
                onRequestHealthAuthorization: {
                    await viewModel.syncFromHealth()
                },
                onComplete: { route, companion, didRequestAuthorization in
                    let active = companion.map { activateCompanion($0) }
                    if let route {
                        Task {
                            await viewModel.switchRoute(to: route)
                            startCompanion(on: route, companion: active)
                        }
                    }
                    showOnboarding = false
                    // 引导结束后统一补一次同步与提醒检查（用户未选线路时同样需要）。
                    Task {
                        // 用户选择"暂不授权"时不再弹系统框，交由首页的「去授权」入口触发。
                        await viewModel.syncFromHealth(requestsAuthorization: didRequestAuthorization)
                        runCompanionChecks()
                        detectOvertakeAndGenerateDiary()
                        checkCompanionNodeProgress()
                        checkActivityNotifications()
                        NotificationScheduler.shared.requestAuthorization()
                        NotificationScheduler.shared.scheduleDailyNotifications(dailyStepGoal: appState?.dailyStepGoal ?? 6000)
                        NotificationScheduler.shared.checkLongTimeNoOpen()
                    }
                }
            )
        }
    }
}
