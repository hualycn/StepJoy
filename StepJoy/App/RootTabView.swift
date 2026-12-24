// 管理主标签、页面跳转、生命周期事件和弹层。
// 读取共享展示状态，业务操作统一交给 JourneySyncCoordinator。
// 由 StepJoyApp 创建。

import SwiftUI
import Combine

struct RootTabView: View {
    let coordinator: JourneySyncCoordinator
    private var viewModel: MainViewModel { coordinator.viewModel }
    private var routes: [Route] { viewModel.journey.routes }

    @State private var selectedTab: Tab = .home
    @State private var presentedSheet: Sheet?
    @State private var showOnboarding = false
    @State private var toastNotice: String? = nil
#if DEBUG
    /// 组件全形态预览（仅 DEBUG）：用于在没有真实桌面组件的情况下核对各 family 的渲染。
    @State private var debugWidgetPreview = false
#endif

    private var appState: AppState? { viewModel.state }
    private var currentRoute: Route? { coordinator.currentRoute }
    private var currentCompanion: Companion? { coordinator.currentCompanion }

    private var userDistance: Double {
        viewModel.journey.currentProgress?.totalDistance ?? 0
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
        case "journal":
            selectedTab = .journal
        case "companion/diary":
            selectedTab = .companion
            presentedSheet = .diary
        case "companion":
            selectedTab = .companion
        case "routes/picker":
            selectedTab = .home
            presentedSheet = .routes
        case "settings/goal":
            presentedSheet = .settings
        case "widgets":
            presentedSheet = .info(.widgets)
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

        // 手账展示鸣沙山，其他页面继续用川藏线检查长线路布局和调位。
        let demo = screen == "journal" ? "河西走廊·丝路古道" : "318川藏线"
        if let route = routes.first(where: { $0.name == demo }) ?? routes.first {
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
            if let index = arguments.firstIndex(of: "-companionKm"),
               arguments.indices.contains(index + 1), let km = Double(arguments[index + 1]), km.isFinite {
                coordinator.updatePosition(km * 1000)
            }
            switch screen {
            case "journal":
                if let mock = coordinator.health as? MockHealthDataProvider {
                    mock.add(steps: 8200, distance: 1_118_000)
                    await coordinator.syncFromHealth()
                    viewModel.journey.celebrations.reset()
                }
                selectedTab = .journal
            case "friend":
                selectedTab = .companion
            case "position":
                selectedTab = .companion
                presentedSheet = .position
            case "route":
                if let mock = coordinator.health as? MockHealthDataProvider,
                   let index = arguments.firstIndex(of: "-routeKm"),
                   arguments.indices.contains(index + 1),
                   let km = Double(arguments[index + 1]), km.isFinite, km > 0 {
                    mock.add(distance: min(km * 1000, route.totalDistance))
                    await coordinator.syncFromHealth()
                    viewModel.journey.celebrations.reset()
                    viewModel.overtakeEvent = nil
                }
                selectedTab = .route
            case "settings":
                selectedTab = .home
                presentedSheet = .settings
            case "picker":
                // 线路选择页：用于核对搜索/筛选/分组收缩的版式。
                selectedTab = .home
                presentedSheet = .routes
            case "widgets":
                // 组件说明页：用于核对配图与说明文案的版式。
                selectedTab = .home
                presentedSheet = .info(.widgets)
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
        case journal

        var title: String {
            switch self {
            case .home: return "首页"
            case .route: return "线路"
            case .companion: return "伙伴"
            case .journal: return "手账"
            }
        }

        var icon: String {
            switch self {
            case .home: return "house.fill"
            case .route: return "map.fill"
            case .companion: return "pawprint.fill"
            case .journal: return "book.closed.fill"
            }
        }
    }

    private enum Sheet: Hashable, Identifiable {
        case menu, settings, routes, companionPicker, position, diary
        case info(SideMenuSheet)

        var id: Self { self }
    }

    @ViewBuilder
    private func sheetContent(_ destination: Sheet) -> some View {
        switch destination {
        case .menu:
            SideMenuListView(
                onSelectSheet: { presentedSheet = .info($0) },
                onOpenSettings: { presentedSheet = .settings },
                onDismiss: { presentedSheet = nil }
            )
        case .position:
            if let route = currentRoute {
                CompanionPositionSheet(
                    route: route, currentDistance: companionDistance, userDistance: userDistance,
                    onConfirm: { distance in
                        coordinator.updatePosition(distance)
                        presentedSheet = nil
                    },
                    onCancel: { presentedSheet = nil }
                )
            }
        case .diary:
            DiaryListView(companion: currentCompanion, route: currentRoute)
        case .info(let sheet):
            SideMenuSheetView(
                sheet: sheet,
                routes: routes,
                routeSummaries: viewModel.journey.routeSummaries,
                installDate: appState?.installDate
            )
        case .settings:
            SettingsView(
                dailyStepGoal: appState?.dailyStepGoal ?? 6000,
                currentRouteName: currentRoute?.name,
                onRemindersChange: coordinator.scheduleNotifications,
                onGoalChange: coordinator.changeGoal,
                onResetProgress: { Task { await coordinator.resetCurrentRouteProgress() } },
                onDismiss: { presentedSheet = nil }
            )
        case .companionPicker:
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
                    presentedSheet = nil
                },
                onCancel: { presentedSheet = nil }
            )
        case .routes:
            RouteListSheet(
                routes: routes,
                currentRoute: currentRoute,
                routeSummaries: viewModel.journey.routeSummaries,
                averageDailyDistance: viewModel.activity.recentAvgDailyDistance,
                yesterdaySteps: yesterdaySteps
            ) { route in
                presentedSheet = nil
                selectRoute(route)
            }
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeTab(
                model: HomeViewModel(main: viewModel, companion: currentCompanion,
                                     companionDistance: companionDistance),
                onOpenMenu: { presentedSheet = .menu },
                onOpenRoutePicker: { presentedSheet = .routes },
                onRefresh: refreshAll,
                onRequestAuthorization: { Task { await requestHealthAuthorization() } },
                onOpenSettings: { presentedSheet = .settings },
                onPlan: coordinator.choosePlan
            )
            .tabItem {
                Label(Tab.home.title, systemImage: Tab.home.icon)
                    .accessibilityIdentifier("tab.home")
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
                    .accessibilityIdentifier("tab.route")
            }
            .tag(Tab.route)

            CompanionTab(
                currentCompanionProgress: coordinator.currentCompanionProgress,
                companion: currentCompanion,
                route: currentRoute,
                userDistance: userDistance,
                companionDistance: companionDistance,
                onOpenPicker: { presentedSheet = .companionPicker },
                onOpenPosition: { presentedSheet = .position },
                onOpenDiary: { presentedSheet = .diary }
            )
            .tabItem {
                Label(Tab.companion.title, systemImage: Tab.companion.icon)
                    .accessibilityIdentifier("tab.companion")
            }
            .tag(Tab.companion)

            JournalTab(onSelectRoute: { presentedSheet = .routes })
                .tabItem {
                    Label(Tab.journal.title, systemImage: Tab.journal.icon)
                        .accessibilityIdentifier("tab.journal")
                }
                .tag(Tab.journal)
        }
        .modifier(ArtworkSession(journey: viewModel.journey, page: selectedTab.rawValue))
        // Tab 选中态用加深橙：亮橙在白底上对比度不足，选中项需要更清晰。
        .tint(Color.themeAccentText)
        .sheet(item: $presentedSheet) { sheet in
            sheetContent(sheet).appAppearance()
        }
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
                .inVisiblePane(alignment: .top)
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
                .inVisiblePane(alignment: .bottom)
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
            .interactiveDismissDisabled()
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
