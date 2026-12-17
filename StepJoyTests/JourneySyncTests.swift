// 行程同步回归测试，涵盖归属、重放、并发、失败恢复。
// 使用应用真实的 SwiftData 模型和模拟的健康数据源。
// 每个测试拥有独立容器。

import XCTest
import SwiftData
@testable import StepJoy

@MainActor
final class JourneySyncTests: XCTestCase {
    private var database: ModelContainer!

    private func makeFixture() throws -> (ModelContainer, MockHealthDataProvider, JourneySyncCoordinator) {
        let db = try AppDatabase.make(inMemory: true)
        database = db
        let context = db.mainContext
        for name in ["A", "B"] {
            context.insert(Route(name: name, totalDistance: 5000))
        }
        try context.save()
        let health = MockHealthDataProvider()
        let coordinator = AppContainer(modelContext: context, health: health).makeCoordinator()
        XCTAssertTrue(coordinator.loadLocalState())
        return (db, health, coordinator)
    }

    func testFailedReadThenLateSamplesBelongToOriginalHalfOpenPeriods() async throws {
        let (db, health, coordinator) = try makeFixture()
        let store = SwiftDataProgressStore(context: db.mainContext)
        let routes = coordinator.viewModel.journey.routes
        let start = Date.now.addingTimeInterval(-600)
        try store.loadState().installDate = start
        try store.select(routes[0], at: start + 100, reset: false)
        try coordinator.viewModel.journey.reload()
        health.add(at: start - 10, steps: 999)
        health.add(at: start + 10, steps: 888)
        health.add(at: start + 100, steps: 100, distance: 70)
        health.failChanges = true
        await coordinator.switchRoute(to: routes[1])
        XCTAssertNotNil(coordinator.viewModel.errorMessage)
        XCTAssertNil(try store.loadState().lastSyncAt)
        let boundary = try XCTUnwrap(store.selections().last?.start)
        health.add(at: boundary, steps: 25)
        health.failChanges = false
        await coordinator.syncFromHealth()
        health.add(at: start + 110, steps: 50, distance: 35)
        await coordinator.syncFromHealth()
        XCTAssertEqual(routes[0].progress?.totalSteps, 150)
        XCTAssertEqual(routes[0].progress?.totalDistance, 105)
        XCTAssertEqual(routes[1].progress?.totalSteps, 25)
        XCTAssertNil(coordinator.viewModel.errorMessage)
    }

    func testResetDoesNotReplayPendingStepsOrEraseAnotherRoute() async throws {
        let (db, health, coordinator) = try makeFixture()
        let routes = coordinator.viewModel.journey.routes
        await coordinator.switchRoute(to: routes[0])
        health.add(steps: 125)
        await coordinator.switchRoute(to: routes[1])
        let beforeReset = Date.now
        health.add(steps: 100)
        await coordinator.resetCurrentRouteProgress()
        health.add(at: beforeReset, steps: 1000)
        health.add(steps: 40, distance: 24)
        health.replay = true
        await coordinator.syncFromHealth()
        await coordinator.syncFromHealth()
        XCTAssertEqual(routes[0].progress?.totalSteps, 125)
        XCTAssertEqual(routes[1].progress?.totalSteps, 40)
        XCTAssertEqual(routes[1].progress?.totalDistance, 24)
        XCTAssertEqual(try db.mainContext.fetchCount(FetchDescriptor<RouteSelectionPeriod>()), 2)
    }

    func testRollbackRestoresProgressCreditsAndBothAnchors() async throws {
        let (db, health, coordinator) = try makeFixture()
        let routes = coordinator.viewModel.journey.routes
        await coordinator.switchRoute(to: routes[0])
        health.add(steps: 1000, distance: 700)
        await coordinator.syncFromHealth()
        let state = try XCTUnwrap(coordinator.appState)
        let anchor = HealthSyncAnchor(steps: state.stepAnchor, distance: state.distanceAnchor)
        let lastSync = state.lastSyncAt
        let brokenStore = SwiftDataProgressStore(context: db.mainContext) {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        health.add(steps: 500, distance: 350)
        do {
            try await HealthSyncService(provider: health, store: brokenStore).synchronize(routes: routes)
            XCTFail("保存应当失败")
        } catch {
            XCTAssertEqual((error as? CocoaError)?.code, .fileWriteOutOfSpace)
        }
        XCTAssertEqual(state.lastSyncAt, lastSync)
        XCTAssertEqual(state.stepAnchor, anchor.steps)
        XCTAssertEqual(state.distanceAnchor, anchor.distance)
        XCTAssertEqual(routes[0].progress?.totalSteps, 1000)
        await coordinator.syncFromHealth()
        await coordinator.syncFromHealth()
        XCTAssertEqual(routes[0].progress?.totalSteps, 1500)
        XCTAssertEqual(routes[0].progress?.totalDistance, 1050)
    }

    func testFailedStatisticsDoNotConsumeChanges() async throws {
        let (_, health, coordinator) = try makeFixture()
        let route = coordinator.viewModel.journey.routes[0]
        await coordinator.switchRoute(to: route)
        let anchor = coordinator.appState?.stepAnchor
        health.add(steps: 350)
        health.failTotals = true
        await coordinator.syncFromHealth()
        XCTAssertEqual(coordinator.appState?.stepAnchor, anchor)
        health.failTotals = false
        await coordinator.syncFromHealth()
        XCTAssertEqual(route.progress?.totalSteps, 350)
    }

    func testDeletionAndAnchorReplayNeverRemoveEarnedProgress() async throws {
        let (_, health, coordinator) = try makeFixture()
        let route = coordinator.viewModel.journey.routes[0]
        await coordinator.switchRoute(to: route)
        let date = Date.now
        health.add(at: date, steps: 400, distance: 300)
        await coordinator.syncFromHealth()
        health.replaceSamples(with: [.init(date: date, steps: 100, distance: 150)])
        await coordinator.syncFromHealth()
        XCTAssertEqual(route.progress?.totalSteps, 400)
        XCTAssertEqual(route.progress?.totalDistance, 300)
        XCTAssertEqual(coordinator.viewModel.activity.todaySteps, 100)
        health.replaceSamples(with: [])
        await coordinator.syncFromHealth()
        XCTAssertEqual(route.progress?.totalSteps, 400)
    }

    func testColdDeliveryRestoresSelectionBeforeFetchingAndUpdatesDistanceOnly() async throws {
        let (db, health, first) = try makeFixture()
        let route = first.viewModel.journey.routes[0]
        await first.completeOnboarding(route: route, companion: nil)
        health.add(steps: 1000, distance: 700)
        await first.syncFromHealth()
        first.stopObserving()
        let cold = AppContainer(modelContext: db.mainContext, health: health).makeCoordinator()
        var writes: [Double] = []
        cold.publishWidget = { input, _ in
            XCTAssertEqual(health.deliveriesFinished, writes.count)
            writes.append(input.userDistance)
        }
        cold.startObserving()
        health.add(steps: 500, distance: 350)
        await health.simulateHealthDataChange().value
        XCTAssertEqual(cold.currentRoute?.id, route.id)
        XCTAssertEqual(route.progress?.totalSteps, 1500)
        health.add(distance: 50)
        await health.simulateHealthDataChange().value
        XCTAssertEqual(cold.widgetSnapshotInput().userDistance, 1100)
        XCTAssertEqual(health.deliveriesFinished, 2)
        XCTAssertEqual(writes, [1050, 1100])
    }

    func testSwitchWaitsForPendingSync() async throws {
        let (_, health, coordinator) = try makeFixture()
        let routes = coordinator.viewModel.journey.routes
        await coordinator.switchRoute(to: routes[0])
        health.add(steps: 55)
        var resumeRead: CheckedContinuation<Void, Never>?
        health.beforeRead = {
            await withCheckedContinuation { resumeRead = $0 }
        }
        let sync = Task { await coordinator.syncFromHealth() }
        for _ in 0..<1000 where resumeRead == nil { await Task.yield() }
        guard let resumeRead else { return XCTFail("健康读取没有开始") }
        let selection = Task { await coordinator.switchRoute(to: routes[1]) }
        await Task.yield()
        XCTAssertEqual(coordinator.currentRoute?.id, routes[0].id)
        health.beforeRead = nil
        resumeRead.resume()
        await sync.value
        await selection.value
        XCTAssertEqual(coordinator.currentRoute?.id, routes[1].id)
        XCTAssertEqual(routes[0].progress?.totalSteps, 55)
        XCTAssertEqual(routes[1].progress?.totalSteps ?? 0, 0)
    }

    func testEmptyReadIsNotAuthorizationDenial() async throws {
        let (_, health, coordinator) = try makeFixture()
        health.hasData = false
        await coordinator.syncFromHealth()
        XCTAssertFalse(coordinator.viewModel.authorizationDenied)
        XCTAssertTrue(coordinator.viewModel.needsHealthGuidance)
        XCTAssertNil(coordinator.viewModel.activity.userSteps(on: .now))
        health.hasData = true
        health.totalDistance = 50
        await coordinator.syncFromHealth()
        XCTAssertFalse(coordinator.viewModel.needsHealthGuidance)
        XCTAssertEqual(coordinator.viewModel.activity.todayDistance, 50)
    }

    func testOnboardingPublishesOnlyAfterSelectionAndPartnerAreSaved() async throws {
        let (db, _, coordinator) = try makeFixture()
        let route = coordinator.viewModel.journey.routes[0]
        let fox = Companion(name: "阿步", type: .fox, personality: .energetic, mode: .fixed, dailySteps: 6000)
        var writes = 0
        coordinator.publishWidget = { input, force in
            XCTAssertTrue(force)
            XCTAssertEqual(input.route?.id, route.id)
            XCTAssertEqual(input.companion?.id, fox.id)
            XCTAssertFalse(db.mainContext.hasChanges)
            writes += 1
        }
        await coordinator.completeOnboarding(route: route, companion: fox)
        XCTAssertEqual(writes, 1)
        XCTAssertTrue(coordinator.viewModel.hasCompletedOnboarding)
    }

    func testFailedRouteChangeKeepsOpenSelection() async throws {
        let (db, _, coordinator) = try makeFixture()
        let routes = coordinator.viewModel.journey.routes
        await coordinator.switchRoute(to: routes[0])
        let store = SwiftDataProgressStore(context: db.mainContext) { throw CocoaError(.fileWriteOutOfSpace) }
        XCTAssertThrowsError(try store.select(routes[1], at: .now, reset: false))
        XCTAssertEqual(try store.loadState().currentRoute?.id, routes[0].id)
        let periods = try store.selections()
        XCTAssertEqual(periods.count, 1)
        XCTAssertNil(periods.first?.end)
    }
}
