//
//  WidgetSnapshotBuilderTests.swift
//  StepJoyTests
//
//  职责：锁定组件快照的口径：百分比、已点亮节点、当前路段、剩余距离都必须与 App 内一致。
//  依赖：WidgetSnapshotBuilder、RouteDisplayBuilder、CompletionEstimator。
//  被谁使用：单元测试。
//
//  为什么长这样的测试：组件与 App 会同时展示同一组数字，两处只要有一点不一致
//  （例如百分比四舍五入方式不同）就会被用户当成 bug，所以口径要写成测试。
//

import XCTest
@testable import StepJoy

@MainActor
final class WidgetSnapshotBuilderTests: XCTestCase {

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return calendar
    }

    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    // MARK: - 构造工具

    private func makeRoute(
        name: String = "徽杭古道",
        kilometers: Double = 20,
        emoji: String = "🥾",
        difficulty: RouteDifficulty = .easy
    ) -> Route {
        Route(name: name, emoji: emoji, totalDistance: kilometers * 1000, difficulty: difficulty)
    }

    private func makeNode(_ name: String, emoji: String = "📍", kilometers: Double) -> NodeDisplayItem {
        NodeDisplayItem(
            id: UUID(),
            name: name,
            emoji: emoji,
            nodeDescription: "",
            distanceFromStart: kilometers * 1000,
            status: .upcoming
        )
    }

    /// 四个节点的短线路：0 / 3 / 8 / 20 km。
    private func shortRouteNodes() -> [NodeDisplayItem] {
        [
            makeNode("起点", emoji: "🌾", kilometers: 0),
            makeNode("江南第一关", emoji: "🏯", kilometers: 3),
            makeNode("蓝天凹", emoji: "⛰️", kilometers: 8),
            makeNode("终点", emoji: "🏁", kilometers: 20),
        ]
    }

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) ?? now
    }

    // MARK: - 线路进度

    /// 组件里的整体完成度、已点亮节点、当前路段与剩余距离，与页面口径一致。
    func testJourneyMatchesPageCalculation() throws {
        let route = makeRoute()
        let result = RouteProgressResult(
            overallPercent: 25,
            prevIndex: 1,
            nextIndex: 2,
            segmentPercent: 40,
            remaining: 3000
        )
        let snapshot = WidgetSnapshotBuilder.make(
            .init(
                now: now,
                route: route,
                userDistance: 5000,
                progressResult: result,
                nodes: shortRouteNodes(),
                calendar: calendar
            )
        )

        let journey = try XCTUnwrap(snapshot.journey)
        XCTAssertEqual(journey.percent, 0.25, accuracy: 0.0001)
        // 起点（里程 0）不算点亮：已走 5 km 只点亮 3 km 那个节点；分母同样不含起点。
        XCTAssertEqual(journey.litNodes, 1, "只点亮 3 km 一个节点（起点不计）")
        XCTAssertEqual(journey.totalNodes, 3)
        XCTAssertEqual(journey.fromNode, "江南第一关")
        XCTAssertEqual(journey.toNode, "蓝天凹")
        XCTAssertEqual(journey.segmentTotalM, 5000, accuracy: 0.5)
        XCTAssertEqual(journey.segmentDoneM, 2000, accuracy: 0.5)
        XCTAssertEqual(journey.remainingToNextM, 3000, accuracy: 0.5)
        XCTAssertEqual(journey.remainingToEndM, 15_000, accuracy: 0.5)
        XCTAssertFalse(journey.isFinished)
    }

    /// 走完整条线路：完成度 1、剩余 0、标记完成、可点亮节点全部点亮（起点不计）。
    func testFinishedRoute() throws {
        let route = makeRoute()
        let result = RouteProgressResult(
            overallPercent: 100,
            prevIndex: 2,
            nextIndex: nil,
            segmentPercent: 100,
            remaining: 0
        )
        let snapshot = WidgetSnapshotBuilder.make(
            .init(
                now: now,
                route: route,
                userDistance: 20_000,
                progressResult: result,
                nodes: shortRouteNodes(),
                calendar: calendar
            )
        )

        let journey = try XCTUnwrap(snapshot.journey)
        XCTAssertEqual(journey.percent, 1, accuracy: 0.0001)
        XCTAssertEqual(journey.remainingToEndM, 0, accuracy: 0.5)
        XCTAssertEqual(journey.litNodes, 3)
        XCTAssertEqual(journey.totalNodes, 3)
        XCTAssertTrue(journey.isFinished)
    }

    /// 没有选中线路时 journey 为 nil（组件走"选一条线路"空态），不影响其它字段。
    func testNoRouteProducesNilJourney() {
        let snapshot = WidgetSnapshotBuilder.make(.init(now: now, calendar: calendar))
        XCTAssertNil(snapshot.journey)
        XCTAssertNil(snapshot.companion)
        XCTAssertTrue(snapshot.isAuthorized)
        XCTAssertEqual(snapshot.today.goal, 6000)
    }

    /// 「预计完成」文案与线路页共用 CompletionEstimator，不能各写一套。
    func testEstimatedFinishTextMatchesEstimator() throws {
        let route = makeRoute(kilometers: 100)
        let snapshot = WidgetSnapshotBuilder.make(
            .init(
                now: now,
                route: route,
                userDistance: 40_000,
                nodes: shortRouteNodes(),
                recentAverageDailyDistance: 5000,
                calendar: calendar
            )
        )
        let journey = try XCTUnwrap(snapshot.journey)
        XCTAssertEqual(
            journey.estimatedFinishText,
            CompletionEstimator.text(remainingDistance: 60_000, averageDailyDistance: 5000)
        )
        XCTAssertEqual(journey.estimatedFinishText, "12天")
    }

    // MARK: - 今日数据

    func testTodayFieldsArePassedThrough() {
        let snapshot = WidgetSnapshotBuilder.make(
            .init(
                now: now,
                isAuthorized: false,
                dailyStepGoal: 8000,
                todaySteps: 2000,
                todayDistance: 1400,
                todayCalories: 78,
                todayActiveMinutes: 12,
                calendar: calendar
            )
        )

        XCTAssertFalse(snapshot.isAuthorized)
        XCTAssertEqual(snapshot.today.goal, 8000)
        XCTAssertEqual(snapshot.today.steps, 2000)
        XCTAssertEqual(snapshot.today.distanceM, 1400, accuracy: 0.001)
        XCTAssertEqual(snapshot.today.kcal, 78, accuracy: 0.001)
        XCTAssertEqual(snapshot.today.activeMinutes, 12)
        XCTAssertEqual(snapshot.today.remainingSteps, 6000)
        XCTAssertFalse(snapshot.today.isGoalReached)
        XCTAssertEqual(snapshot.dayStart, calendar.startOfDay(for: now))
        XCTAssertTrue(snapshot.isTodayDataFresh, "读到了今天的数据：组件可以照实显示")
    }

    /// 回归：跨天后还没读到今天的数据时，快照不能把昨天的步数挂在今天名下。
    ///
    /// 场景：App 整夜在前台，00:05 组件的今日步数先归零（正确），随后 App 在当天第一次同步完成前
    /// 又写了一次快照——`todaySteps` 还是昨天的 8,000。组件按 `dayStart` 判断跨天兜不住这种情况
    /// （快照本身就是跨天后写的），于是又会显示"今天 8,000 步"。
    func testStaleTodayValuesAreZeroedWhenTodayHasNotBeenRead() {
        let snapshot = WidgetSnapshotBuilder.make(
            .init(
                now: now,
                dailyStepGoal: 6000,
                todaySteps: 8_000,
                todayDistance: 6_000,
                todayCalories: 320,
                todayActiveMinutes: 80,
                isTodayDataFresh: false,
                calendar: calendar
            )
        )

        XCTAssertEqual(snapshot.today.steps, 0, "没读到今天的值就不能把昨天的步数写进组件")
        XCTAssertEqual(snapshot.today.distanceM, 0, accuracy: 0.001)
        XCTAssertEqual(snapshot.today.kcal, 0, accuracy: 0.001)
        XCTAssertEqual(snapshot.today.activeMinutes, 0)
        XCTAssertFalse(snapshot.isTodayDataFresh, "同时要告诉组件这个 0 是占位，别显示成「今天 0 步」")
        // 目标与日期照常带上：组件仍要显示新一天的目标环。
        XCTAssertEqual(snapshot.today.goal, 6000)
        XCTAssertEqual(snapshot.dayStart, calendar.startOfDay(for: now))
    }

    /// 超额达成照实显示 124%，不四舍五入成 100%。
    func testGoalPercentKeepsOvershoot() {
        let today = TodaySnapshot(steps: 7412, distanceM: 5400, goal: 6000, kcal: 268, activeMinutes: 32)
        XCTAssertEqual(today.percentText, "124")
        XCTAssertEqual(today.progress, 1, accuracy: 0.0001)
        XCTAssertTrue(today.isGoalReached)
        XCTAssertEqual(today.remainingSteps, 0)
    }

    // MARK: - 近 7 天

    /// 周数据按日期升序、最多 7 条（多出来的旧记录要丢掉）。
    func testWeeklyKeepsLatestSevenInAscendingOrder() {
        let records = (-8...0).map { offset in
            DailyStepRecord(date: day(offset), steps: 1000 + offset, distance: Double(1000 + offset))
        }

        let snapshot = WidgetSnapshotBuilder.make(
            .init(now: now, weekly: records.shuffled(), calendar: calendar)
        )

        XCTAssertEqual(snapshot.weekly.count, 7)
        XCTAssertEqual(snapshot.weekly.map(\.date), snapshot.weekly.map(\.date).sorted())
        XCTAssertEqual(snapshot.weekly.first?.date, day(-6))
        XCTAssertEqual(snapshot.weekly.last?.date, day(0))
    }

    // MARK: - 伙伴

    func testCompanionGapSignAndRouteTotal() throws {
        let route = makeRoute(kilometers: 20)
        let companion = Companion(
            name: "阿步",
            type: .fox,
            personality: .energetic,
            mode: .fixed,
            dailySteps: 6000
        )
        let snapshot = WidgetSnapshotBuilder.make(
            .init(
                now: now,
                route: route,
                userDistance: 5000,
                companion: companion,
                companionDistance: 7000,
                calendar: calendar
            )
        )

        let companionSnapshot = try XCTUnwrap(snapshot.companion)
        XCTAssertEqual(companionSnapshot.gapM, 2000, accuracy: 0.001)
        XCTAssertTrue(companionSnapshot.isCompanionAhead)
        XCTAssertEqual(companionSnapshot.routeTotalM, 20_000, accuracy: 0.001)
        XCTAssertFalse(companionSnapshot.dialogue.isEmpty)
    }

    /// 没有伙伴时 companion 为 nil（伙伴组件走引导态），不影响线路。
    func testNoCompanionProducesNilCompanion() {
        let snapshot = WidgetSnapshotBuilder.make(
            .init(now: now, route: makeRoute(), userDistance: 1000, calendar: calendar)
        )
        XCTAssertNil(snapshot.companion)
        XCTAssertNotNil(snapshot.journey)
    }

    // MARK: - 换条线路走

    /// 第一行永远是当前线路；候选按「最近走过 → 同难度完成度最高」补齐。
    func testRouteRowsPreferRecentlyWalkedThenSameDifficulty() {
        let current = makeRoute(name: "318川藏线", kilometers: 2140, emoji: "🚵", difficulty: .hard)
        let recentlyWalked = makeRoute(name: "环青海湖", kilometers: 360, emoji: "🚴", difficulty: .moderate)
        let sameDifficulty = makeRoute(name: "京杭大运河", kilometers: 1794, emoji: "🛶", difficulty: .hard)
        let easy = makeRoute(name: "漓江精华", kilometers: 20, emoji: "⛵", difficulty: .easy)

        let snapshot = WidgetSnapshotBuilder.make(
            .init(
                now: now,
                route: current,
                userDistance: 1_000_000,
                routes: [current, recentlyWalked, sameDifficulty, easy],
                routeSummaries: [
                    RouteSummary(route: current, doneDistance: 1_000_000, percent: 46, totalSteps: 0),
                    RouteSummary(route: recentlyWalked, doneDistance: 60_000, percent: 17, totalSteps: 0),
                    RouteSummary(route: sameDifficulty, doneDistance: 0, percent: 0, totalSteps: 0),
                ],
                // 最近走过的那条线路 updatedAt 更接近现在，因此优先入选。
                walkedRouteUpdatedAt: [
                    recentlyWalked.id: day(-1),
                    easy.id: day(-30),
                ],
                calendar: calendar
            )
        )

        XCTAssertEqual(snapshot.routeCandidates.first?.name, "318川藏线")
        XCTAssertEqual(snapshot.routeCandidates.first?.isCurrent, true)
        XCTAssertLessThanOrEqual(snapshot.routeCandidates.count, WidgetSnapshotBuilder.maxRouteRows)
        XCTAssertTrue(snapshot.routeCandidates.contains { $0.name == "环青海湖" })
        XCTAssertTrue(snapshot.routeCandidates.contains { $0.name == "京杭大运河" })
        XCTAssertEqual(snapshot.routeCandidates.first?.percent ?? 0, 0.46, accuracy: 0.001)
    }

    /// 全新用户（任何线路都没走过）：按里程给出最短的几条入门线路，组件不留白。
    func testRouteRowsFallBackToShortestRoutes() {
        let long = makeRoute(name: "318川藏线", kilometers: 2140, emoji: "🚵", difficulty: .hard)
        let short = makeRoute(name: "漓江精华", kilometers: 20, emoji: "⛵", difficulty: .easy)
        let medium = makeRoute(name: "环青海湖", kilometers: 360, emoji: "🚴", difficulty: .moderate)

        let snapshot = WidgetSnapshotBuilder.make(
            .init(now: now, routes: [long, medium, short], calendar: calendar)
        )

        XCTAssertEqual(
            snapshot.routeCandidates.map(\.name),
            ["漓江精华", "环青海湖", "318川藏线"],
            "没有当前线路时按里程升序给出候选，最多三行"
        )
        XCTAssertTrue(snapshot.routeCandidates.allSatisfy { !$0.isCurrent })
    }
}

extension WidgetSnapshotBuilderTests {
    func testGoalChangeKeepsHealthReadTimeAndRemainingPercentage() {
        let sampled = now.addingTimeInterval(-3600)
        let snapshot = WidgetSnapshotBuilder.make(.init(now: now, healthReadAt: sampled,
                                                        dailyStepGoal: 6000, todaySteps: 1200))
        XCTAssertEqual(snapshot.healthReadAt, sampled)
        XCTAssertEqual(snapshot.generatedAt, now)
        XCTAssertEqual(snapshot.today.percentText, "20")
        XCTAssertEqual(snapshot.today.remainingPercentText, "80")
        XCTAssertEqual(WidgetFormat.lastSyncShortText(nil), "待同步")
    }

    func testWeeklyRangeMovesForwardAtMidnightAndMarksUnknownDays() {
        let before = WidgetPreviewData.snapshot(now: now, calendar: calendar)
        let after = before.resolved(entryDate: day(2), calendar: calendar)
        XCTAssertEqual(after.weekly.map(\.date), (-4...2).map(day))
        XCTAssertTrue(after.weekly.dropLast(2).allSatisfy(\.hasData))
        XCTAssertTrue(after.weekly.suffix(2).allSatisfy { !$0.hasData })
        XCTAssertEqual(after.weekly.last?.steps, 0)
        XCTAssertEqual(after.journey, before.journey)
    }
}
