// 同步完成后结算伙伴、事件、提醒和组件。
// 与前台和后台同步共用相同的顺序，距离单独发生变化也会执行。
// 依赖 SwiftData、CompanionProgressService 和 WidgetRefresher。

import Foundation
import SwiftData

extension JourneySyncCoordinator {
    var appState: AppState? { viewModel.state }
    var currentRoute: Route? { viewModel.journey.currentRoute }

    private var userDistance: Double { viewModel.journey.currentProgress?.totalDistance ?? 0 }

    var currentCompanion: Companion? {
        if let active = appState?.currentCompanion { return active }
        return (try? modelContext.fetch(FetchDescriptor<Companion>()))?.first { $0.isActive }
    }

    private var currentCompanionProgress: CompanionRouteProgress? {
        guard let companion = currentCompanion, let route = currentRoute else { return nil }
        let all = (try? modelContext.fetch(FetchDescriptor<CompanionRouteProgress>())) ?? []
        return all.first { $0.companion.id == companion.id && $0.route.id == route.id }
    }

    var companionDisplay: CompanionDisplay {
        CompanionDisplay(
            route: currentRoute,
            routeCoordinates: viewModel.journey.routeCoordinates,
            routeNodeDistances: viewModel.journey.routeNodeDistances,
            progress: currentCompanionProgress,
            service: companionService
        )
    }

    var companionDistance: Double { companionDisplay.distance }

    private func userSteps(on day: Date) -> Int? { viewModel.activity.userSteps(on: day) }


    func runPostSyncTasks(forceWidgetRefresh: Bool) async {
        await prepareCompanionStepDataIfNeeded()
        settleCompanionProgress()
        checkCompanionNodeProgress()
        let overtakeEvent = detectOvertakeAndGenerateDiary()
        checkActivityNotifications()
        let isMilestone = overtakeEvent != nil
            || viewModel.journey.celebrations.celebratedNode != nil
            || viewModel.journey.celebrations.finishedRouteName != nil
        refreshWidgets(force: isMilestone || forceWidgetRefresh)
        if let overtakeEvent { viewModel.overtakeEvent = overtakeEvent }
    }

    func settleCompanionProgress() {
        guard let companion = currentCompanion, let route = currentRoute else { return }
        companionService.settle(
            context: modelContext,
            companion: companion,
            route: route,
            userStepsForDay: { day in self.userSteps(on: day) }
        )
    }

    func startCompanion(on route: Route) {
        companionService.start(companion: currentCompanion, route: route, context: modelContext)
    }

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


    func prepareCompanionStepDataIfNeeded() async {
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
        await viewModel.activity.loadDailyStepRecords(days: days)
    }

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

    private func checkCompanionNodeProgress() {
        guard let companion = currentCompanion, let route = currentRoute else { return }
        companionService.checkNodeProgress(
            context: modelContext,
            companion: companion,
            route: route,
            companionDistance: companionDistance
        )
    }

    private func checkActivityNotifications() {
        guard viewModel.activity.todaySteps != lastReconciledSteps else { return }
        lastReconciledSteps = viewModel.activity.todaySteps
        reconcileNotificationsWithCurrentSteps()
    }

    func reconcileNotificationsWithCurrentSteps() {
        guard !AppEnvironment.isTesting else { return }
        let scheduler = NotificationScheduler.shared
        scheduler.checkActivityNotifications(todaySteps: viewModel.activity.todaySteps)
        scheduler.cancelTodayEveningGoalReminderIfMet(
            dailyStepGoal: appState?.dailyStepGoal ?? 6000,
            todaySteps: viewModel.activity.todaySteps
        )
    }


    func widgetSnapshotInput(now: Date = .now) -> WidgetSnapshotBuilder.Input {
        WidgetSnapshotBuilder.Input(
            now: now,
            isAuthorized: !viewModel.authorizationDenied,
            dailyStepGoal: appState?.dailyStepGoal ?? 6000,
            todaySteps: viewModel.activity.todaySteps,
            todayDistance: viewModel.activity.todayDistance,
            todayCalories: viewModel.activity.todayCalories,
            todayActiveMinutes: viewModel.activity.todayActiveMinutes,
            isTodayDataFresh: viewModel.activity.hasFreshTodayData,
            route: currentRoute,
            userDistance: userDistance,
            progressResult: viewModel.journey.progressResult,
            nodes: viewModel.journey.displayModel?.nodes ?? [],
            weekly: viewModel.activity.weeklyData,
            recentAverageDailyDistance: viewModel.activity.recentAvgDailyDistance,
            companion: currentCompanion,
            companionDistance: companionDistance,
            companionDialogue: companionDialogueText(),
            routes: viewModel.journey.routes,
            routeSummaries: viewModel.journey.routeSummaries,
            walkedRouteUpdatedAt: walkedRouteUpdatedAt()
        )
    }

    func refreshWidgets(force: Bool = false) {
        WidgetRefresher.update(widgetSnapshotInput(), force: force)
    }

    private func walkedRouteUpdatedAt() -> [UUID: Date] {
        let progresses = (try? modelContext.fetch(FetchDescriptor<RouteProgress>())) ?? []
        return progresses
            .filter { $0.totalDistance > 0 }
            .reduce(into: [:]) { result, progress in
                let id = progress.route.id
                if let existing = result[id], existing >= progress.updatedAt { return }
                result[id] = progress.updatedAt
            }
    }

    private func companionDialogueText() -> String? {
        guard let companion = currentCompanion else { return nil }
        return CompanionDialogueEngine().dialogueForPosition(
            userDistance: userDistance,
            companionDistance: companionDistance,
            companion: companion
        )
    }
}

extension JourneySyncCoordinator {
    func updatePosition(_ distance: Double) {
        guard let companion = currentCompanion, let route = currentRoute else { return }
        companionService.updatePosition(context: modelContext, companion: companion, route: route,
                                        displayDistance: distance, userStepsForDay: userSteps)
        refreshWidgets(force: true)
    }

    func changeGoal(_ goal: Int) {
        appState?.dailyStepGoal = goal
        do {
            try modelContext.save()
            scheduleNotifications()
            refreshWidgets(force: true)
        } catch {
            modelContext.rollback()
            viewModel.report(error)
        }
    }

    func scheduleNotifications() {
        guard !AppEnvironment.isTesting else { return }
        let scheduler = NotificationScheduler.shared
        scheduler.requestAuthorization()
        scheduler.scheduleDailyNotifications(dailyStepGoal: appState?.dailyStepGoal ?? 6000)
        scheduler.scheduleNoExerciseReminders(todaySteps: viewModel.activity.todaySteps,
                                               yesterdaySteps: viewModel.activity.yesterdaySteps)
        scheduler.checkLongTimeNoOpen()
        reconcileNotificationsWithCurrentSteps()
    }
}
