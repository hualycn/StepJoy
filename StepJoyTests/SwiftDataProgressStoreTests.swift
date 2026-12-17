// 在与应用相同的模型上验证持久化边界。
// 依赖 SwiftData 和可注入的提交动作。
// 每个测试使用独立的内存或磁盘数据库。

import XCTest
import SwiftData
@testable import StepJoy

@MainActor
final class SwiftDataProgressStoreTests: XCTestCase {
    func testLoadStateFirstTimeCreatesOne() async throws {
        let database = try AppDatabase.make(inMemory: true)
        let store = SwiftDataProgressStore(context: database.mainContext)
        let state = try store.loadState()
        XCTAssertTrue(try store.loadState() === state)
        XCTAssertEqual(try database.mainContext.fetchCount(FetchDescriptor<AppState>()), 1)
    }

    func testSaveStateRoundTrips() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "test.store")
        do {
            let database = try AppDatabase.make(url: url)
            let store = SwiftDataProgressStore(context: database.mainContext)
            let state = try store.loadState()
            state.dailyStepGoal = 9000
            let route = Route(name: "测试", totalDistance: 5000)
            database.mainContext.insert(route)
            try store.select(route, at: .now, reset: false)
        }
        let reopened = try AppDatabase.make(url: url)
        let store = SwiftDataProgressStore(context: reopened.mainContext)
        XCTAssertEqual(try store.loadState().dailyStepGoal, 9000)
        XCTAssertEqual(try store.loadState().currentRoute?.name, "测试")
        XCTAssertEqual(try store.selections().count, 1)
    }

    func testSaveProgressInsertsThenUpdates() async throws {
        let db = try AppDatabase.make(inMemory: true)
        let store = SwiftDataProgressStore(context: db.mainContext)
        let route = Route(name: "测试", totalDistance: 1000)
        db.mainContext.insert(route)
        try store.select(route, at: .now, reset: false)
        let period = try XCTUnwrap(store.selections().first)
        for steps in [100, 250, 250] {
            let bucket = HealthUpdate.Bucket(period: period, day: period.start,
                                             total: HealthSnapshot(steps: steps, distance: 500))
            try store.commit(.init(totals: [bucket], anchor: .empty, date: .now), routes: [route])
            XCTAssertEqual(try store.loadAllProgress()[route.id]?.totalSteps, steps)
        }
        XCTAssertEqual(period.credits.count, 1)
        XCTAssertEqual(route.progress?.totalDistance, 500)
    }
}
