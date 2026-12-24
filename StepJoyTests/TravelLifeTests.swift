import ImageIO
import SwiftData
import XCTest

@testable import StepJoy

@MainActor
final class TravelLifeTests: XCTestCase {
    private func date(_ day: String) throws -> Date {
        try XCTUnwrap(TravelCalendar.date(day, local: true)).addingTimeInterval(36_000)
    }

    private func partner(_ type: CompanionType) -> Companion {
        Companion(
            name: type.displayName, type: type, personality: type.defaultPersonality, mode: .fixed,
            dailySteps: 6000)
    }

    func testTemporaryGoalExpiresForHomeWidgetAndNextReminder() async throws {
        let morning = try date("2026.12.14")
        let tomorrow = try date("2026.12.15")
        let state = AppState(dailyStepGoal: 6000)
        state.planDay = "2026.12.14"
        state.planGoal = MorningPlan.easy.goal(state.dailyStepGoal)
        XCTAssertEqual(state.effectiveGoal(on: morning), 4200)
        XCTAssertEqual(state.effectiveGoal(on: tomorrow), 6000)
        XCTAssertEqual(MorningPlan.extra.goal(100000), 100000)
        XCTAssertEqual(MorningPlan.easy.goal(1000), 1000)
        let snapshot = WidgetSnapshotBuilder.make(.init(now: morning, dailyStepGoal: 4200, standardGoal: 6000))
        XCTAssertEqual(snapshot.today.goal, 4200)
        XCTAssertEqual(snapshot.resolved(entryDate: tomorrow).today.goal, 6000)
        let plan = ReminderPlan(now: morning)
        let items = plan.reminders(goal: 4200, standardGoal: 6000, today: 0, yesterday: nil) { $0 == .eveningGoal }
        XCTAssertTrue(items.first?.body.contains("4200") == true)
        XCTAssertTrue(items.dropFirst().allSatisfy { $0.body.contains("6000") })
    }

    func testDailyInteractionAndProgressSurviveCompanionSwitch() async throws {
        let db = try AppDatabase.make(inMemory: true)
        let context = db.mainContext
        let state = try SwiftDataProgressStore(context: context).loadState()
        let monday = try date("2026.12.14")
        let fox = partner(.fox)
        let bear = partner(.bear)
        context.insert(fox)
        context.insert(bear)
        state.currentCompanion = fox
        let life = TravelLife(context: context)
        try life.prepare(state: state, at: monday)
        try life.settle(state: state, interaction: true, now: monday)
        let profile = try XCTUnwrap(try context.fetch(FetchDescriptor<TravelProfile>()).first)
        XCTAssertEqual(profile.points, 1)
        fox.outfit = "flower"
        state.currentCompanion = bear
        try life.settle(state: state, interaction: true, now: monday)
        XCTAssertEqual(profile.points, 1)
        XCTAssertEqual(bear.outfit, "plain")
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TravelLetter>()), 2)
        try life.settle(state: state, interaction: true, now: date("2026.12.15"))
        XCTAssertEqual(profile.points, 2)
        XCTAssertEqual(fox.outfit, "flower")
        XCTAssertEqual(Friendship.level(29), 0)
        XCTAssertEqual(Friendship.level(30), 1)
        XCTAssertEqual(Friendship.level(300), 3)
        XCTAssertEqual(Friendship.level(601), 4)
    }

    func testFirstSundayAndMondayReset() async throws {
        let day = TravelDay(day: "2026.12.20", goal: 6000)
        day.active = true
        day.traveled = true
        let week = TravelWeek(monday: day.week, start: day.day, days: [day])
        XCTAssertEqual(day.week, "2026.12.14")
        XCTAssertEqual(week.tasks.map(\.target), [1, 1, 1])
        XCTAssertEqual(week.completed, 2)
        let next = TravelWeek(monday: "2026.12.21", start: day.day, days: [day])
        XCTAssertEqual(next.tasks.map(\.target), [4, 2, 3])
        XCTAssertEqual(next.completed, 0)
        XCTAssertEqual(TravelCalendar.monday("2027.01.01"), "2026.12.28")
    }

    func testChangingPartnerKeepsFirstJourneyLetterAndReadStatus() async throws {
        let db = try AppDatabase.make(inMemory: true)
        let context = db.mainContext
        let state = try SwiftDataProgressStore(context: context).loadState()
        let time = try date("2026.12.14")
        let fox = partner(.fox)
        let bear = partner(.bear)
        context.insert(fox)
        context.insert(bear)
        state.currentCompanion = fox
        let life = TravelLife(context: context)
        try life.prepare(state: state, at: time)
        let card = TravelEntry(
            key: "day.2026.12.14", kind: .postcard, place: "敦煌·鸣沙山月牙泉", route: "河西走廊", date: time, goal: 6000)
        let credit = JournalDistance(key: card.day, day: card.day, route: card.route)
        credit.meters = 250
        credit.paired = true
        context.insert(card)
        context.insert(credit)
        try context.save()
        try life.settle(state: state, now: time)
        let request = FetchDescriptor<TravelLetter>(predicate: #Predicate { $0.key == "journey.2026.12.14" })
        let letter = try XCTUnwrap(context.fetch(request).first)
        letter.opened = true
        state.currentCompanion = bear
        try context.save()
        try life.settle(state: state, now: time + 60)
        XCTAssertEqual(try context.fetchCount(request), 1)
        let retained = try XCTUnwrap(context.fetch(request).first)
        XCTAssertEqual(retained.sender, fox.typeRaw)
        XCTAssertTrue(retained.opened)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TravelLetter>()), 3)
    }

    func testChapterDistanceOnceWeeklyGoldAndLevelMail() async throws {
        let db = try AppDatabase.make(inMemory: true)
        let context = db.mainContext
        let state = try SwiftDataProgressStore(context: context).loadState()
        let monday = try date("2026.12.14")
        let fox = partner(.fox)
        context.insert(fox)
        state.currentCompanion = fox
        let life = TravelLife(context: context)
        try life.prepare(state: state, at: monday)
        let profile = try XCTUnwrap(try context.fetch(FetchDescriptor<TravelProfile>()).first)
        var history = [DailyStepRecord]()
        for i in 0..<4 {
            let day = "2026.12.1\(4+i)"
            let time = try date(day)
            let card = TravelEntry(
                key: "day." + day, kind: .postcard, place: "敦煌·鸣沙山月牙泉", route: "河西走廊", date: time, goal: 6000)
            context.insert(card)
            let credit = JournalDistance(key: day, day: day, route: card.route)
            credit.meters = 450
            credit.paired = true
            context.insert(credit)
            try context.save()
            history.append(DailyStepRecord(date: time, steps: 6200, distance: 450))
            try life.settle(state: state, snapshots: history, now: time)
            try life.settle(state: state, snapshots: history, now: time)
            XCTAssertEqual(profile.points, (i + 1) * 8 + (i >= 2 ? 10 : 0))
            XCTAssertTrue(card.postmarked)
            if i == 0 {
                XCTAssertEqual(card.storyID, RoadStory.camel.id)
                try card.chooseStory(1, context: context)
                try card.chooseStory(0, context: context)
                XCTAssertEqual(card.choice, 1)
            }
            let awards = try context.fetch(FetchDescriptor<TravelEntry>()).filter { $0.key.hasPrefix("week.") }
            XCTAssertEqual(awards.count, i >= 2 ? 1 : 0)
            if i >= 2 { XCTAssertEqual(awards.first?.gold, i == 3) }
        }
        let letters = try context.fetch(FetchDescriptor<TravelLetter>())
        XCTAssertEqual(letters.filter { $0.key == "level.1" }.count, 1)
        XCTAssertEqual(profile.pairedDays, 4)
        XCTAssertEqual(letters.filter { $0.key.hasPrefix("journey.") }.count, 4)
    }

    func testMilestonesBaselineAndUncreditedDistance() async throws {
        XCTAssertEqual(
            TravelLife.milestones(after: 10_000, through: 6_010_000), [50, 100, 500, 1000, 2000, 5000, 6000])
        XCTAssertEqual(TravelLife.milestones(after: 2300, through: 7000), [])
        let db = try AppDatabase.make(inMemory: true)
        let context = db.mainContext
        let route = Route(name: "测试线路", totalDistance: 20000)
        context.insert(route)
        let store = SwiftDataProgressStore(context: context)
        let state = try store.loadState()
        let start = try date("2026.12.14")
        var journal = TravelJournal(context: context)
        try journal.prepare(at: start)
        let life = TravelLife(context: context)
        try life.prepare(state: state, at: start)
        try store.select(route, at: start, reset: false)
        let period = try XCTUnwrap(store.selections().first)
        state.firstCompanionAt = start + 60
        let bucket = HealthUpdate.Bucket(
            period: period, day: start, total: HealthSnapshot(steps: 1, distance: 11000),
            windows: [.init(firstMovement: start + 10, distance: nil)])
        let update = HealthUpdate(
            totals: [bucket], anchor: .empty, date: start + 300, changedActivityDays: ["2026.12.14"])
        let broken = SwiftDataProgressStore(context: context) { throw CocoaError(.fileWriteOutOfSpace) }
        try context.save()
        XCTAssertThrowsError(try broken.commit(update, routes: [route]))
        let profile = try XCTUnwrap(try context.fetch(FetchDescriptor<TravelProfile>()).first)
        XCTAssertEqual(profile.meters, 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TravelDay>()), 0)
        try store.commit(update, routes: [route])
        try store.commit(update, routes: [route])
        try life.settle(state: state, now: start + 300)
        XCTAssertEqual(profile.meters, 11000)
        XCTAssertEqual(profile.pairedDays, 0)
        let days = try context.fetch(FetchDescriptor<TravelDay>())
        XCTAssertEqual(days.first?.needsActivity, true)
        let delayed = DailyStepRecord(date: start, steps: 6100, distance: 11000)
        try life.settle(state: state, refreshed: [delayed], now: date("2026.12.28"))
        XCTAssertTrue(days.first?.reached == true)
        XCTAssertFalse(days.first?.needsActivity == true)
        try store.select(route, at: start + 400, reset: true)
        XCTAssertEqual(profile.meters, 11000)
        let medals = try context.fetch(FetchDescriptor<TravelEntry>()).filter { $0.kind == "mileage" }
        XCTAssertEqual(medals.count, 2)
    }

    func testMapProjectsFromLocalCoordinatesAndInterpolates() async throws {
        let route = Route(name: "环湖", totalDistance: 100)
        let a = RouteNode(name: "甲", latitude: 30, longitude: 110)
        let b = RouteNode(name: "乙", latitude: 30, longitude: 111)
        let stops = [
            RouteSegment(order: 0, distanceFromStart: 0, route: route, node: a),
            RouteSegment(order: 1, distanceFromStart: 100, route: route, node: b),
        ]
        let map = FootprintPath(stops: stops, size: CGSize(width: 320, height: 240))
        XCTAssertEqual(map.position(at: 50)?.x, 160)
        XCTAssertEqual(map.position(at: 101), map.points.last)
        XCTAssertTrue(FootprintPath(stops: [], size: .zero).points.isEmpty)
    }

    func testMapProjectionFitsWideAndSmallCanvasesWithoutReversingDirection() async throws {
        let route = Route(name: "峡谷", totalDistance: 100)
        let start = RouteNode(name: "西南", latitude: 30, longitude: 110)
        let end = RouteNode(name: "东北", latitude: 31, longitude: 111)
        let stops = [
            RouteSegment(order: 0, distanceFromStart: 0, route: route, node: start),
            RouteSegment(order: 1, distanceFromStart: 100, route: route, node: end),
        ]
        let sizes = [CGSize(width: 1000, height: 240), CGSize(width: 24, height: 20)]

        for size in sizes {
            let path = FootprintPath(stops: stops, size: size)
            let origin = try XCTUnwrap(path.points.first)
            let destination = try XCTUnwrap(path.points.last)
            XCTAssertLessThan(origin.x, destination.x)
            XCTAssertGreaterThan(origin.y, destination.y)
            for point in path.points {
                XCTAssertTrue((0...size.width).contains(point.x))
                XCTAssertTrue((0...size.height).contains(point.y))
            }
            let midpoint = try XCTUnwrap(path.position(at: 50))
            XCTAssertEqual(midpoint.x, size.width / 2, accuracy: 0.001)
            XCTAssertEqual(midpoint.y, size.height / 2, accuracy: 0.001)
        }
        XCTAssertEqual(FootprintPath(stops: stops, size: .zero).points, [.zero, .zero])
    }

    func testStoryCoverageAndReportBoundaries() async throws {
        XCTAssertEqual(Set(RoadStory.all.map(\.id)).count, RoadStory.all.count)
        for theme in TravelTheme.allCases {
            XCTAssertGreaterThanOrEqual(RoadStory.all.filter { $0.id.hasPrefix(theme.rawValue + ".") }.count, 4)
        }
        for story in RoadStory.all {
            XCTAssertEqual(story.choices.count, 2)
            XCTAssertEqual(story.endings.count, 2)
            XCTAssertNotEqual(story.endings.first, story.endings.last)
        }
        let a = JournalDistance(key: "1", day: "2026.12.01", route: "甲")
        let b = JournalDistance(key: "2", day: "2026.10.01", route: "乙")
        let c = JournalDistance(key: "3", day: "2025.12.01", route: "甲")
        a.meters = 200
        b.meters = 400
        c.meters = 900
        let unknown = TravelDay(day: a.day, goal: 1000)
        let month = TravelReport(period: "2026.12", days: [unknown], credits: [a, b, c], entries: [])
        XCTAssertEqual(month.meters, 200)
        XCTAssertNil(month.steps)
        XCTAssertEqual(TravelReport(period: "2026", days: [], credits: [a, b, c], entries: []).meters, 600)
    }

    func testSaveExportsOnlyArchivedPostcardAndRepairsMissingFile() async throws {
        let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let files = ArtworkFiles(root: dir)
        let queue = ArtworkQueue(files: files)
        let art = TravelArtwork(kind: .postcard, place: "曲院风荷", subtitle: "2026.12.15")
        let request = ArtRequest(art: art, collected: true)
        let original = await queue.postcardData(art)
        let file = await files.url(request)
        XCTAssertEqual(original, try Data(contentsOf: file))
        try FileManager.default.removeItem(at: file)
        let repaired = await queue.postcardData(art)
        XCTAssertNotNil(repaired)
        let stamp = await queue.postcardData(.init(kind: .honor, place: "一生的旅伴"))
        XCTAssertNil(stamp)
        for kind in [TravelArtwork.Kind.mileage, .honor] {
            let medal = await files.load(.init(art: .init(kind: kind, place: "100 公里"), collected: true))
            XCTAssertEqual(medal?.width, 480)
        }
    }
}
