//
//  SwiftDataProgressStoreTests.swift
//  StepJoyTests
//
//  职责：验证 AppState 首次创建、RouteProgress 首次插入与二次更新。
//  依赖：SwiftData in-memory 容器、SwiftDataProgressStore。
//  被谁使用：单元测试。
//

import XCTest
import SwiftData
@testable import StepJoy

@MainActor
final class SwiftDataProgressStoreTests: XCTestCase {

    /// 内存容器（必须由测试用例持有，原因见 TestModelContainer 的说明）。
    private var db: TestModelContainer!

    private func makeStore() throws -> (SwiftDataProgressStore, ModelContext) {
        db = try TestModelContainer(models: [
            RouteNode.self,
            Route.self,
            RouteSegment.self,
            RouteProgress.self,
            AppState.self,
        ])
        return (SwiftDataProgressStore(context: db.context), db.context)
    }

    func testLoadStateFirstTimeCreatesOne() throws {
        let (store, context) = try makeStore()
        let state = try store.loadState()
        XCTAssertNotNil(state.installDate)

        let fetched = try context.fetch(FetchDescriptor<AppState>())
        XCTAssertEqual(fetched.count, 1)
    }

    func testSaveStateRoundTrips() throws {
        let (store, _) = try makeStore()
        let state = try store.loadState()
        state.installDate = Date(timeIntervalSince1970: 1_000)
        try store.saveState(state)

        let reloaded = try store.loadState()
        XCTAssertEqual(reloaded.installDate.timeIntervalSince1970, 1_000, accuracy: 0.001)
    }

    func testSaveProgressInsertsThenUpdates() throws {
        let (store, context) = try makeStore()
        let route = Route(name: "测试线路", totalDistance: 1000)
        context.insert(route)

        let progress = RouteProgress(totalSteps: 100, totalDistance: 500, route: route)
        try store.saveProgress(progress)

        let loaded = try store.loadProgress(for: route)
        XCTAssertEqual(loaded?.totalSteps, 100)

        loaded?.totalSteps = 250
        if let loaded {
            try store.saveProgress(loaded)
        }

        let reloaded = try store.loadProgress(for: route)
        XCTAssertEqual(reloaded?.totalSteps, 250)
    }
}
