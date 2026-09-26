//
//  MainViewModelTests.swift
//  StepJoyTests
//
//  职责：全 Mock 依赖下验证线路切换、增量累加、节点庆祝。
//  依赖：MainViewModel、Mock 系列实现。
//  被谁使用：单元测试。
//

import SwiftData
import XCTest
@testable import StepJoy

@MainActor
final class MainViewModelTests: XCTestCase {

    private func makeSUT(
        health: MockHealthDataProvider? = nil,
        store: MockProgressStore? = nil
    ) -> MainViewModel {
        // 内存容器提供 modelContext（仅 DailyStepRecord 缓存会写入）。
        let schema = Schema([DailyStepRecord.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try! ModelContainer(for: schema, configurations: [configuration])
        return MainViewModel(
            healthProvider: health ?? MockHealthDataProvider(),
            routeProvider: MockRouteProvider(),
            store: store ?? MockProgressStore(),
            calculator: ProgressCalculator(),
            celebrationRules: [NodeCrossedRule()],
            modelContext: container.mainContext
        )
    }

    func testSwitchRouteKeepsIndependentProgress() async {
        let health = MockHealthDataProvider()
        let store = MockProgressStore()
        let vm = makeSUT(health: health, store: store)
        await vm.loadAll()

        XCTAssertEqual(vm.routes.count, 2)
        // 首次使用不默认选线：需用户主动选择后才产生进度。
        XCTAssertNil(vm.currentRoute)

        let first = vm.routes[0]
        await vm.switchRoute(to: first)
        XCTAssertEqual(vm.currentRoute?.name, "环湖漫游")

        health.incrementSteps = 100
        await vm.syncFromHealth()
        XCTAssertEqual(vm.currentProgress?.totalSteps, 100)

        let second = vm.routes[1]
        // 切换时时间窗内没有新步数：切换前的增量应留在原线路，新线路保持 0。
        health.incrementSteps = 0
        await vm.switchRoute(to: second)
        XCTAssertEqual(vm.currentRoute?.name, "城市散步")
        XCTAssertEqual(vm.currentProgress?.totalSteps ?? 0, 0)

        await vm.switchRoute(to: first)
        XCTAssertEqual(vm.currentProgress?.totalSteps, 100)
    }

    func testSyncAccumulatesIncrement() async {
        let health = MockHealthDataProvider()
        health.incrementSteps = 200
        health.incrementDistance = 300
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.switchRoute(to: vm.routes[0])
        await vm.syncFromHealth()

        XCTAssertEqual(vm.currentProgress?.totalSteps, 200)
        XCTAssertEqual(vm.currentProgress?.totalDistance ?? 0, 300, accuracy: 0.001)
    }

    func testCrossingNodeTriggersCelebration() async {
        let health = MockHealthDataProvider()
        health.incrementDistance = 12000
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.switchRoute(to: vm.routes[0])
        await vm.syncFromHealth()

        XCTAssertNotNil(vm.celebratedNode)
        XCTAssertEqual(vm.celebratedNode?.name, "樱花亭")
    }

    func testAuthorizationDeniedSetsFlag() async {
        let health = MockHealthDataProvider()
        health.shouldFailAuthorization = true
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.syncFromHealth()

        XCTAssertTrue(vm.authorizationDenied)
    }

    func testRequestAuthorizationAgainTriggersDialogWhenUndetermined() async {
        let health = MockHealthDataProvider()
        health.authorizationUndetermined = true
        let vm = makeSUT(health: health)
        await vm.loadAll()

        let requested = await vm.requestAuthorizationAgain()

        XCTAssertTrue(requested)
        XCTAssertTrue(health.authorized)
    }

    func testRequestAuthorizationAgainNeedsSettingsWhenDecided() async {
        let health = MockHealthDataProvider()
        health.authorizationUndetermined = false
        let vm = makeSUT(health: health)
        await vm.loadAll()

        let requested = await vm.requestAuthorizationAgain()

        XCTAssertFalse(requested)
    }

    func testSuccessfulSyncStartsObserving() async {
        let health = MockHealthDataProvider()
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.syncFromHealth()

        XCTAssertTrue(health.isObserving)
    }

    func testStopObservingStopsProvider() async {
        let health = MockHealthDataProvider()
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.syncFromHealth()

        vm.stopObserving()
        XCTAssertFalse(health.isObserving)
    }

    func testObservedChangeTriggersDebouncedSyncOnce() async {
        let health = MockHealthDataProvider()
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.switchRoute(to: vm.routes[0])
        await vm.syncFromHealth()

        health.incrementSteps = 500
        health.incrementDistance = 900
        // 连续两次变化通知，去抖后应只同步一次（否则步数会累加成 1000）。
        health.simulateHealthDataChange()
        health.simulateHealthDataChange()

        let debounced = XCTestExpectation(description: "debounced sync finishes")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            debounced.fulfill()
        }
        await fulfillment(of: [debounced], timeout: 3)

        XCTAssertEqual(vm.currentProgress?.totalSteps, 500)
        XCTAssertEqual(vm.currentProgress?.totalDistance ?? 0, 900, accuracy: 0.001)
    }
}