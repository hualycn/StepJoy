// 串行处理启动、健康投递、手动刷新、引导、切换和重置。
// 依赖 HealthSyncService 和各页状态，所有入口先恢复本地数据。
// AppEnvironment 在界面出现前启动监听。

import Foundation
import SwiftData

@MainActor
final class JourneySyncCoordinator {
    let viewModel: MainViewModel
    let companionService: CompanionProgressService
    let modelContext: ModelContext
    // 独立启动、预览和测试也需保证容器比上下文及模型活得久。
    private let database: ModelContainer
    let health: HealthDataProvider
    var publishWidget: ((WidgetSnapshotBuilder.Input, Bool) -> Void)?
    private let queue = SyncQueue()
    private var pendingDelivery: Task<Void, Never>?
    private var observing = false

    init(viewModel: MainViewModel, health: HealthDataProvider,
         companionService: CompanionProgressService, modelContext: ModelContext) {
        self.viewModel = viewModel
        self.health = health
        self.companionService = companionService
        self.modelContext = modelContext
        self.database = modelContext.container
    }

    @discardableResult
    func loadLocalState() -> Bool {
        if viewModel.state != nil { return true }
        do {
            let journey = viewModel.journey
            let state = try journey.store.loadState()
            try journey.load()
            var journal = TravelJournal(context: modelContext)
            try journal.prepare(at: .now)
            try TravelLife(context: modelContext).prepare(state: state)
            viewModel.state = state
            return true
        } catch {
            viewModel.report(error)
            return false
        }
    }

    func loadAll() async {
        defer { viewModel.isLoading = false }
        guard loadLocalState(), viewModel.hasCompletedOnboarding else { return }
        await syncFromHealth(forceWidgetRefresh: true)
    }

    func requestHealthAuthorization() async {
        do {
            try await health.requestAuthorization()
            viewModel.authorizationDenied = false
        } catch {
            viewModel.report(error)
        }
    }

    func requestAuthorizationAgain() async -> Bool {
        let undetermined = await health.isAuthorizationUndetermined()
        if undetermined { await requestHealthAuthorization() }
        await syncFromHealth(forceWidgetRefresh: true)
        return undetermined
    }

    func startObserving() {
        guard !observing else { return }
        observing = true
        health.startObservingChanges { [weak self] in
            await self?.receiveDelivery()
        }
    }

    func stopObserving() {
        observing = false
        pendingDelivery?.cancel()
        pendingDelivery = nil
        health.stopObservingChanges()
    }

    private func receiveDelivery() async {
        guard observing else { return }
        if let pendingDelivery {
            await pendingDelivery.value
            return
        }
        // 同一批回调共享任务，均在组件快照落盘之后才向系统确认。
        let delivery = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let self else { return }
            self.pendingDelivery = nil
            guard self.loadLocalState(), self.viewModel.hasCompletedOnboarding || self.currentRoute != nil else { return }
            await self.syncFromHealth()
        }
        pendingDelivery = delivery
        await delivery.value
    }

    func syncFromHealth(refreshWeeklyHistory: Bool = false, forceWidgetRefresh: Bool = false) async {
        await queue.run { [self] in
            guard loadLocalState() else { return }
            await synchronize(history: refreshWeeklyHistory, forceWidget: forceWidgetRefresh)
        }
    }

    private func synchronize(history: Bool = false, forceWidget: Bool) async {
        startObserving()
        viewModel.errorMessage = nil
        viewModel.authorizationDenied = false
        let journey = viewModel.journey
        let sync = HealthSyncService(provider: health, store: journey.store)
        do {
            try await sync.synchronize(routes: journey.routes)
            try journey.reload(celebrate: true)
        } catch {
            viewModel.report(error)
        }
        do {
            try await viewModel.activity.refresh(forceHistory: history)
        } catch {
            viewModel.report(error)
        }
        if viewModel.hasCompletedOnboarding || currentRoute != nil {
            await runPostSyncTasks(forceWidgetRefresh: forceWidget)
        }
    }

    func switchRoute(to route: Route) async {
        await queue.run { [self] in
            guard loadLocalState(), currentRoute?.id != route.id else { return }
            do {
                await prepareCompanionStepDataIfNeeded()
                settleCompanionProgress()
                try viewModel.journey.select(route, at: .now)
                startCompanion(on: route)
                await synchronize(forceWidget: true)
            } catch {
                viewModel.report(error)
            }
        }
    }

    func resetCurrentRouteProgress() async {
        await queue.run { [self] in
            guard loadLocalState(), let route = currentRoute else { return }
            do {
                try viewModel.journey.select(route, at: .now, reset: true)
                viewModel.overtakeEvent = nil
                refreshWidgets(force: true)
            } catch {
                viewModel.report(error)
            }
        }
    }

    func completeOnboarding(route: Route?, companion: Companion?) async {
        await queue.run { [self] in
            guard loadLocalState(), let state = appState, !viewModel.hasCompletedOnboarding else { return }
            do {
                if let route { try viewModel.journey.select(route, at: .now) }
                if let companion { activateCompanion(companion) }
                if let route { startCompanion(on: route) }
                state.hasCompletedOnboarding = true
                try modelContext.save()
                await synchronize(forceWidget: true)
            } catch {
                modelContext.rollback()
                viewModel.report(error)
            }
        }
    }
}
