//
//  JourneySyncCoordinator.swift
//  StepJoy
//
//  职责：健康数据同步之后的统一收尾链路——影子补数 → 伙伴结算 → 节点到达 → 超越检测/日记 →
//       提醒校正 → 桌面组件快照。原先是 RootTabView 的私有方法，只能由界面触发；
//       抽到这里是为了让**健康数据后台投递唤醒**时也能跑到同一条链路（界面可能根本没出现）。
//       业务逻辑一行不改：全部转调 CompanionProgressService / WidgetRefresher / NotificationScheduler
//       等既有实现，本类只负责"取数 + 编排顺序"。
//  依赖：MainViewModel、CompanionProgressService、WidgetRefresher、NotificationScheduler、SwiftData。
//  被谁使用：AppEnvironment（App 层装配）、RootTabView（前台各触发点）。
//

import Foundation
import SwiftData
import UIKit

/// 一次收尾执行的结果，供界面决定要不要弹特效。
struct PostSyncOutcome {
    /// 本次是否产生了新的超越事件（同时用于决定组件是否立即刷新）。
    let overtakeEvent: OvertakeEvent?
    /// 是否属于"里程碑"（超越 / 到达节点 / 走完整条线路）：组件需要立刻刷新。
    let isMilestone: Bool

    static let none = PostSyncOutcome(overtakeEvent: nil, isMilestone: false)
}

@MainActor
final class JourneySyncCoordinator {
    private let viewModel: MainViewModel
    private let companionService: CompanionProgressService
    private let modelContext: ModelContext

    /// 最近一次已按步数校正提醒的步数值：避免走路时每次同步都重复增删排期（原 RootTabView 的 @State）。
    private var lastReconciledSteps = -1

    init(
        viewModel: MainViewModel,
        companionService: CompanionProgressService,
        modelContext: ModelContext
    ) {
        self.viewModel = viewModel
        self.companionService = companionService
        self.modelContext = modelContext
    }

    /// 把"健康数据变化（含后台投递）触发的那次同步"接到同一条收尾链路上。
    ///
    /// 用钩子而不是让视图转发：后台投递唤醒时界面可能没有出现，
    /// 这时只有 App 层装配的钩子还活着。
    func bindBackgroundSync() {
        viewModel.onObservedSyncFinished = { [weak self] in
            // 后台唤醒时本地状态可能还没装载（currentRoute 为 nil），
            // 若不先装载，增量会因为"当时没有选中线路"而被丢弃。
            await self?.viewModel.loadLocalStateIfNeeded()
            // 前台时界面自己的触发点（.onChange(今日步数) / 回前台）已经会跑一遍收尾链路，
            // 这里只负责"界面不在/在后台"的场景，避免同一次同步跑两遍。
            guard UIApplication.shared.applicationState != .active else { return }
            await self?.runPostSyncTasks()
        }
    }

    // MARK: - 数据读取（与页面口径完全一致）

    private var appState: AppState? {
        var descriptor = FetchDescriptor<AppState>()
        descriptor.fetchLimit = 1
        return (try? modelContext.fetch(descriptor))?.first
    }

    private var routes: [Route] {
        (try? modelContext.fetch(FetchDescriptor<Route>())) ?? []
    }

    private var currentRoute: Route? { viewModel.currentRoute }

    private var userDistance: Double { viewModel.currentProgress?.totalDistance ?? 0 }

    /// 当前伙伴：优先取全局状态记录的激活伙伴；指针丢失时回退到标记为激活的伙伴。
    private var currentCompanion: Companion? {
        if let active = appState?.currentCompanion { return active }
        return (try? modelContext.fetch(FetchDescriptor<Companion>()))?.first { $0.isActive }
    }

    private var currentCompanionProgress: CompanionRouteProgress? {
        guard let companion = currentCompanion, let route = currentRoute else { return nil }
        let all = (try? modelContext.fetch(FetchDescriptor<CompanionRouteProgress>())) ?? []
        return all.first { $0.companion.id == companion.id && $0.route.id == route.id }
    }

    /// 伙伴在界面上的派生值（距离 / 虚拟坐标），与首页、伙伴页共用 CompanionDisplay。
    private var companionDisplay: CompanionDisplay {
        CompanionDisplay(
            route: currentRoute,
            routeCoordinates: viewModel.routeCoordinates,
            routeNodeDistances: viewModel.routeNodeDistances,
            progress: currentCompanionProgress,
            service: companionService
        )
    }

    /// 伙伴当前位置（结算落库的位置）。
    var companionDistance: Double { companionDisplay.distance }

    /// 查询某一天的用户步数：nil 表示没读到数据（读到 0 步会返回 0）。
    private func userSteps(on day: Date) -> Int? { viewModel.userSteps(on: day) }

    // MARK: - 收尾链路（与原先完全同序）

    /// 数据同步后的统一收尾：影子补数 → 伙伴结算 → 节点到达 → 超越检测/日记 → 运动提醒 → 组件快照。
    ///
    /// 顺序很重要：节点与超越判定都必须基于**结算后**的位置，
    /// 否则会出现"位置已经越过节点/已经反超，事件却按旧位置判定"的错位。
    ///
    /// - Parameter forceWidgetRefresh: true 时无条件请求刷新桌面组件。
    ///   **用户主动查看**（打开 App / 回前台 / 下拉刷新）必须传 true：
    ///   组件的数据否则会停在节流窗口内的旧值，"打开 App 看是新的、切回桌面是旧的"会被当成数据错误。
    ///   这类时刻一天只有几十次，远低于 WidgetKit 的刷新额度。
    @discardableResult
    func runPostSyncTasks(forceWidgetRefresh: Bool = false) async -> PostSyncOutcome {
        await prepareCompanionStepDataIfNeeded()
        settleCompanionProgress()
        checkCompanionNodeProgress()
        let overtakeEvent = detectOvertakeAndGenerateDiary()
        checkActivityNotifications()
        // 桌面组件快照：日常同步走节流，里程碑（刚到节点 / 走完整条线路 / 被超越）立即刷新。
        let isMilestone = overtakeEvent != nil
            || viewModel.celebratedNode != nil
            || viewModel.finishedRouteName != nil
        refreshWidgets(force: isMilestone || forceWidgetRefresh)
        return PostSyncOutcome(overtakeEvent: overtakeEvent, isMilestone: isMilestone)
    }

    /// 下拉刷新：同步健康数据 + 补齐同步后的伙伴/提醒流程。
    @discardableResult
    func refreshAll(forceWidgetRefresh: Bool = false) async -> PostSyncOutcome {
        await viewModel.refreshAll()
        return await runPostSyncTasks(forceWidgetRefresh: forceWidgetRefresh)
    }

    /// 伙伴进度结算（跨天结清 + 今日重算取差）。幂等：重复调用只补"该结算却没结算"的差额。
    func settleCompanionProgress() {
        guard let companion = currentCompanion, let route = currentRoute else { return }
        companionService.settle(
            context: modelContext,
            companion: companion,
            route: route,
            userStepsForDay: { day in self.userSteps(on: day) }
        )
    }

    /// 切换线路后的统一收尾：为新线路建立/恢复伙伴的切入时刻（settledAt = now）并刷新组件。
    func startCompanion(on route: Route) {
        companionService.start(companion: currentCompanion, route: route, context: modelContext)
        refreshWidgets(force: true)
    }

    /// 启用/更换伙伴（业务逻辑在 CompanionProgressService.activate）。
    @discardableResult
    func activateCompanion(_ candidate: Companion) -> Companion {
        let companions = (try? modelContext.fetch(FetchDescriptor<Companion>())) ?? []
        return companionService.activate(
            candidate: candidate,
            existingCompanions: companions,
            appState: appState,
            context: modelContext,
            route: currentRoute,
            userStepsForDay: { day in self.userSteps(on: day) }
        )
    }

    // MARK: - 收尾链路的内部步骤（自 RootTabView 原样搬运）

    /// 影子模式结算前，先把 [结算锚点 − 1 天, 今天] 的缺口天用户步数补齐（天数不设上限）。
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

    /// 检测超越事件并生成日记（数据同步后调用）。
    private func detectOvertakeAndGenerateDiary() -> OvertakeEvent? {
        guard let companion = currentCompanion, let route = currentRoute else { return nil }
        return companionService.detectOvertakeAndGenerateDiary(
            context: modelContext,
            companion: companion,
            route: route,
            userDistance: userDistance,
            companionDistance: companionDistance
        )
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
    func reconcileNotificationsWithCurrentSteps() {
        let scheduler = NotificationScheduler.shared
        scheduler.checkActivityNotifications(todaySteps: viewModel.todaySteps)
        scheduler.cancelTodayEveningGoalReminderIfMet(
            dailyStepGoal: appState?.dailyStepGoal ?? 6000,
            todaySteps: viewModel.todaySteps
        )
    }

    // MARK: - 桌面组件快照

    /// 组装组件快照输入。取值口径与页面展示完全一致（线路进度来自 MainViewModel，
    /// 步数与周数据同源），不在组件侧另算一套。
    func widgetSnapshotInput(now: Date = .now) -> WidgetSnapshotBuilder.Input {
        WidgetSnapshotBuilder.Input(
            now: now,
            isAuthorized: !viewModel.authorizationDenied,
            dailyStepGoal: appState?.dailyStepGoal ?? 6000,
            todaySteps: viewModel.todaySteps,
            todayDistance: viewModel.todayDistance,
            todayCalories: viewModel.todayCalories,
            todayActiveMinutes: viewModel.todayActiveMinutes,
            // 组件与界面同一口径：没读到今天的值时不给数字（见 WidgetSnapshotBuilder.Input.isTodayDataFresh），
            // 否则跨天后第一笔快照会把昨天的步数挂在今天名下。
            isTodayDataFresh: viewModel.hasFreshTodayData,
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

    /// 写入组件快照并按需触发 WidgetKit 刷新（节流规则见 WidgetRefresher）。
    func refreshWidgets(force: Bool = false) {
        WidgetRefresher.update(widgetSnapshotInput(), force: force)
    }

    /// 走过（累计距离 > 0）的线路 → 最近更新时间：入口给组件挑「最近走过」的候选线路。
    private func walkedRouteUpdatedAt() -> [UUID: Date] {
        let progresses = (try? modelContext.fetch(FetchDescriptor<RouteProgress>())) ?? []
        return progresses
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
}
