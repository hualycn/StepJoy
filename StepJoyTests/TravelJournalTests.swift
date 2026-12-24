import SwiftData
import XCTest

@testable import StepJoy

@MainActor
final class TravelJournalTests: XCTestCase {
    func testOldStoreUpgradeAndStampBackfill() async throws {
        let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "StepJoy.store")
        let id = UUID()
        do {
            let old = Schema(
                [
                    RouteNode.self, Route.self, RouteSegment.self, RouteProgress.self, AppState.self,
                    Companion.self, CompanionRouteProgress.self, CompanionDiary.self, OvertakeEvent.self,
                    DailyStepRecord.self, SeedMetadata.self, RouteSelectionPeriod.self, RouteDayCredit.self,
                ],
                version: Schema.Version(2, 0, 0))
            let db = try ModelContainer(
                for: old,
                configurations: [ModelConfiguration(schema: old, url: file, cloudKitDatabase: .none)])
            let route = Route(id: id, name: "环线", totalDistance: 100)
            let place = RouteNode(name: "国贸桥")
            db.mainContext.insert(route)
            db.mainContext.insert(segment(route, place, 0, 0))
            db.mainContext.insert(segment(route, place, 1, 100))
            db.mainContext.insert(RouteProgress(totalDistance: 100, route: route))
            db.mainContext.insert(AppState(currentRoute: route, distanceAnchor: Data([5, 6])))
            try db.mainContext.save()
        }
        let db = try AppDatabase.make(url: file)
        let store = SwiftDataProgressStore(context: db.mainContext)
        let state = try store.loadState()
        XCTAssertEqual(state.currentRoute?.id, id)
        XCTAssertEqual(state.distanceAnchor, Data([5, 6]))
        var journal = TravelJournal(context: db.mainContext)
        try journal.prepare(at: .now)
        try journal.prepare(at: .now)
        let entries = try db.mainContext.fetch(FetchDescriptor<TravelEntry>())
        XCTAssertEqual(Set(entries.map(\.kind)), ["stamp", "finish"])
        XCTAssertEqual(entries.count, 2)
        XCTAssertTrue(entries.allSatisfy { $0.date == nil })
    }

    private func segment(_ route: Route, _ place: RouteNode, _ order: Int, _ distance: Double)
        -> RouteSegment
    {
        RouteSegment(order: order, distanceFromStart: distance, route: route, node: place)
    }

    func testMidnightSplitAndSeparateProgressForChapters() async throws {
        let db = try AppDatabase.make(inMemory: true)
        let context = db.mainContext
        try SeedDataImporter.seedIfNeeded(context: context)
        let routes = try context.fetch(FetchDescriptor<Route>())
        let route = try XCTUnwrap(routes.first { $0.name == "漓江精华" })
        let store = SwiftDataProgressStore(context: context)
        let midnight = Calendar.current.startOfDay(for: .now)
        let start = midnight - 3600
        var journal = TravelJournal(context: context)
        try journal.prepare(at: start)
        try store.select(route, at: start, reset: false)
        let period = try XCTUnwrap(store.selections().first)
        let bucket = HealthUpdate.Bucket(
            period: period, day: start, total: HealthSnapshot(steps: 0, distance: 17000),
            windows: [
                .init(firstMovement: midnight - 100, distance: 3000),
                .init(firstMovement: midnight + 100, distance: 14000),
            ])
        try store.commit(.init(totals: [bucket], anchor: .empty, date: midnight + 110), routes: routes)
        let cards = try context.fetch(FetchDescriptor<TravelEntry>()).filter { $0.kind == "postcard" }
            .sorted { $0.day < $1.day }
        XCTAssertEqual(cards.map(\.place), ["浪石村", "黄布倒影"])
        let contributions = try context.fetch(FetchDescriptor<JournalDistance>())
        XCTAssertEqual(contributions.reduce(0) { $0 + $1.meters }, 17000, accuracy: 0.001)
        let parent = try XCTUnwrap(routes.first { $0.name == "河西走廊·丝路古道" })
        let chapter = try XCTUnwrap(
            routes.first { $0.seriesName == parent.name && $0.chapterIndex == 4 })
        for choice in [parent, chapter] {
            try journal.award(route: choice, from: 0, to: choice.totalDistance, dates: [], goal: 0)
        }
        try context.save()
        let entries = try context.fetch(FetchDescriptor<TravelEntry>())
        XCTAssertEqual(entries.filter { $0.kind == "finish" }.count, 2)
        XCTAssertEqual(entries.filter { $0.place == "敦煌·鸣沙山月牙泉" }.count, 1)
    }

    func testOnlyCommittedTravelUnlocksArtwork() async throws {
        let db = try AppDatabase.make(inMemory: true)
        let context = db.mainContext
        try SeedDataImporter.seedIfNeeded(context: context)
        let routes = try context.fetch(FetchDescriptor<Route>())
        let route = try XCTUnwrap(routes.first { $0.name == "漓江精华" })
        let other = try XCTUnwrap(routes.first { $0.name == "西湖环湖" })
        let start = Calendar.current.startOfDay(for: .now).addingTimeInterval(-3600)
        let store = SwiftDataProgressStore(context: context)
        try store.loadState().installDate = start
        var journal = TravelJournal(context: context)
        try journal.prepare(at: start)
        let health = MockHealthDataProvider()
        try store.select(route, at: start, reset: false)
        let sync = HealthSyncService(provider: health, store: store)
        health.add(at: start + 60, steps: 500)
        try await sync.synchronize(routes: routes)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TravelEntry>()), 0)
        health.add(at: start + 70, distance: 17000)
        let broken = SwiftDataProgressStore(context: context) { throw CocoaError(.fileWriteOutOfSpace) }
        do {
            try await HealthSyncService(provider: health, store: broken).synchronize(routes: routes)
            XCTFail("模拟写入失败")
        } catch {}
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TravelEntry>()), 0)
        try await sync.synchronize(routes: routes)
        try store.select(other, at: start + 80, reset: false)
        health.add(at: start + 90, distance: 50)
        health.replay = true
        try await sync.synchronize(routes: routes)
        try await sync.synchronize(routes: routes)
        try store.select(route, at: .now, reset: true)
        let all = try context.fetch(FetchDescriptor<TravelEntry>())
        let cards = all.filter { $0.kind == "postcard" }
        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(cards.first?.place, "黄布倒影")
        XCTAssertEqual(cards.first?.date, Calendar.current.startOfDay(for: start + 70))
        XCTAssertEqual(
            cards.first?.phase, Daylight(hour: Calendar.current.component(.hour, from: start + 70)).rawValue)
        XCTAssertEqual(all.filter { $0.kind == "stamp" }.count, 5)
        XCTAssertFalse(all.contains { $0.place == "兴坪古镇" })
    }

    func testOnlyPostActivationDistanceGoesOnTheCardAndLateStepsEarnPostmark() async throws {
        let db = try AppDatabase.make(inMemory: true)
        let context = db.mainContext
        try SeedDataImporter.seedIfNeeded(context: context)
        let route = try XCTUnwrap(try context.fetch(FetchDescriptor<Route>()).first { $0.name == "漓江精华" })
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let start = utc.startOfDay(for: .now) - 43200
        let store = SwiftDataProgressStore(context: context)
        let state = try store.loadState()
        state.installDate = start
        try store.select(route, at: start, reset: false)
        var journal = TravelJournal(context: context)
        try journal.prepare(at: start + 10)
        let life = TravelLife(context: context)
        try life.prepare(state: state, at: start + 10)
        let health = MockHealthDataProvider()
        health.add(at: start + 5, distance: 2100)
        health.add(at: start + 20, distance: 120)
        try await HealthSyncService(provider: health, store: store).synchronize(routes: [route])
        XCTAssertEqual(route.progress?.totalDistance, 2220)
        let credits = try context.fetch(FetchDescriptor<JournalDistance>())
        XCTAssertEqual(credits.map(\.meters), [120])
        let card = try XCTUnwrap(try context.fetch(FetchDescriptor<TravelEntry>()).first { $0.kind == "postcard" })
        XCTAssertFalse(card.postmarked)
        let original = card.art
        health.add(at: start + 20, steps: state.dailyStepGoal)
        let activity = DailyActivityService(health: health, context: context)
        try await activity.refresh(forceHistory: true)
        try life.settle(state: state, snapshots: activity.weeklyData)
        XCTAssertTrue(card.postmarked)
        XCTAssertEqual(original, card.art)
    }
}
