//
//  WidgetTimelinePlanTests.swift
//  StepJoyTests
//
//  职责：验证组件时间线的三个时间点与跨天归零。
//  依赖：WidgetTimelinePlan、WidgetSnapshot。
//  被谁使用：单元测试。
//
//  为什么重要：组件不会自己同步健康数据，跨天后的"今日步数"只能靠时间线条目归零。
//  这一条断了，用户第二天早上会看到"昨天步数 + 今天日期"的错误组合。
//

import XCTest
@testable import StepJoy

@MainActor
final class WidgetTimelinePlanTests: XCTestCase {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return calendar
    }

    private func date(day: Int = 27, hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute)) ?? .now
    }

    private func snapshot(dayStart: Date, steps: Int = 7412, todayDataFresh: Bool = true) -> WidgetSnapshot {
        WidgetSnapshot(
            version: WidgetSnapshot.currentVersion,
            generatedAt: dayStart.addingTimeInterval(20 * 3600),
            isAuthorized: true,
            dayStart: dayStart,
            isTodayDataFresh: todayDataFresh,
            today: TodaySnapshot(steps: steps, distanceM: 5400, goal: 6000, kcal: 268, activeMinutes: 32),
            journey: nil,
            companion: nil,
            weekly: [],
            routeCandidates: []
        )
    }

    /// 白天生成时间线：当前 → 22:00 晚间 → 次日 00:00 归零。
    func testEntriesIncludeEveningAndMidnight() {
        let now = date(hour: 10)
        let entries = WidgetTimelinePlan.entries(now: now, snapshot: snapshot(dayStart: calendar.startOfDay(for: now)), calendar: calendar)

        XCTAssertEqual(entries.count, 3)
        XCTAssertEqual(entries[0].date, now)
        XCTAssertFalse(entries[0].isEvening)
        XCTAssertEqual(entries[1].date, date(hour: WidgetTimelinePlan.eveningHour))
        XCTAssertTrue(entries[1].isEvening)
        XCTAssertFalse(entries[1].isNewDay)
        XCTAssertEqual(entries[2].date, date(day: 28, hour: 0))
        XCTAssertTrue(entries[2].isNewDay)
    }

    /// 已经过了 22:00：不再补一条过去的晚间条目，只保留当前与次日归零。
    func testEntriesSkipEveningWhenAlreadyPast() {
        let now = date(hour: 23, minute: 30)
        let entries = WidgetTimelinePlan.entries(now: now, snapshot: snapshot(dayStart: calendar.startOfDay(for: now)), calendar: calendar)

        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].date, now)
        XCTAssertTrue(entries[0].isEvening)
        XCTAssertEqual(entries[1].date, date(day: 28, hour: 0))
    }

    /// 还没有快照时不做跨天判断（组件走空态，不存在"昨天的数字"）。
    func testEntriesWithoutSnapshotHaveNoNewDayFlag() {
        let entries = WidgetTimelinePlan.entries(now: date(hour: 10), snapshot: nil, calendar: calendar)
        XCTAssertTrue(entries.allSatisfy { !$0.isNewDay })
    }

    /// 跨天条目必须把今日归零，并标记"今日数据不可用"，让组件给占位而不是 0 步。
    func testResolvedZerosTodayAfterMidnight() {
        let dayStart = calendar.startOfDay(for: date(hour: 10))
        let snapshot = snapshot(dayStart: dayStart)

        let nextDay = snapshot.resolved(entryDate: date(day: 28, hour: 0), calendar: calendar)

        XCTAssertEqual(nextDay.today.steps, 0)
        XCTAssertEqual(nextDay.today.distanceM, 0, accuracy: 0.001)
        XCTAssertEqual(nextDay.today.kcal, 0, accuracy: 0.001)
        XCTAssertEqual(nextDay.today.goal, 6000, "目标与线路信息保留")
        XCTAssertEqual(nextDay.dayStart, snapshot.dayStart)
        XCTAssertFalse(nextDay.isTodayDataFresh, "归零后的 0 是占位值，不是「今天走了 0 步」")
        XCTAssertFalse(nextDay.hasTodayData(for: date(day: 28, hour: 9), calendar: calendar))
    }

    /// 同一天内不改数字（否则每次时间线刷新都会把步数抹掉）。
    func testResolvedKeepsTodayWithinSameDay() {
        let dayStart = calendar.startOfDay(for: date(hour: 10))
        let snapshot = snapshot(dayStart: dayStart)

        let sameDay = snapshot.resolved(entryDate: date(hour: 22), calendar: calendar)

        XCTAssertEqual(sameDay.today.steps, 7412)
        XCTAssertTrue(sameDay.isTodayDataFresh)
        XCTAssertTrue(sameDay.hasTodayData(for: date(hour: 22), calendar: calendar))
    }

    // MARK: - 今日数据可不可信

    /// 快照属于哪一天，只有那一天的数字可信：第二天即使快照还没被重写，也不能照实显示。
    func testHasTodayDataOnlyForSnapshotDay() {
        let snapshot = snapshot(dayStart: calendar.startOfDay(for: date(hour: 20)))

        XCTAssertTrue(snapshot.hasTodayData(for: date(hour: 22), calendar: calendar))
        XCTAssertFalse(snapshot.hasTodayData(for: date(day: 28, hour: 0), calendar: calendar))
        XCTAssertFalse(snapshot.hasTodayData(for: date(day: 28, hour: 9), calendar: calendar))
    }

    /// App 今天同步过、但当时还没读到今天的健康数据（`hasFreshTodayData == false`）：
    /// 数字是 0，但这个 0 只能当占位——组件不能显示"今天 0 步"。
    func testHasTodayDataFalseWhenTodayHasNotBeenRead() {
        let dayStart = calendar.startOfDay(for: date(hour: 9))
        let snapshot = snapshot(dayStart: dayStart, steps: 0, todayDataFresh: false)

        XCTAssertFalse(snapshot.hasTodayData(for: date(hour: 9), calendar: calendar))
        XCTAssertFalse(snapshot.resolved(entryDate: date(hour: 9), calendar: calendar).hasTodayData(for: date(hour: 9), calendar: calendar))
    }

    /// 反过来：确实读到过 0 步（用户当天没动）时，0 是可以照实显示的。
    func testHasTodayDataTrueForRealZeroSteps() {
        let snapshot = snapshot(dayStart: calendar.startOfDay(for: date(hour: 9)), steps: 0)

        XCTAssertTrue(snapshot.hasTodayData(for: date(hour: 9), calendar: calendar))
    }

    // MARK: - 白天兜底刷新

    /// 白天：每 30 分钟回来重读一次快照（兜住被系统丢掉的主动刷新）。
    func testNextRefreshFallsBackEveryThirtyMinutesDuringDay() {
        XCTAssertEqual(
            WidgetTimelinePlan.nextRefresh(after: date(hour: 10), calendar: calendar),
            date(hour: 10, minute: 30)
        )
        XCTAssertEqual(
            WidgetTimelinePlan.nextRefresh(after: date(hour: 6, minute: 45), calendar: calendar),
            date(hour: 7, minute: 15)
        )
    }

    /// 白天最后一次兜底不越过 22:00：21:50 的那次直接排到 22:00。
    func testNextRefreshStopsAtEveningBoundary() {
        XCTAssertEqual(
            WidgetTimelinePlan.nextRefresh(after: date(hour: 21, minute: 50), calendar: calendar),
            date(hour: 22)
        )
    }

    /// 凌晨（<6:00）：排到当天 6:00，白天一开始就对齐一次。
    func testNextRefreshBeforeDawnWaitsForMorning() {
        XCTAssertEqual(
            WidgetTimelinePlan.nextRefresh(after: date(hour: 5, minute: 50), calendar: calendar),
            date(hour: 6)
        )
        // 跨天条目刚归零后的 00:10 也一样，不会把额度花在夜里。
        XCTAssertEqual(
            WidgetTimelinePlan.nextRefresh(after: date(day: 28, hour: 0, minute: 10), calendar: calendar),
            date(day: 28, hour: 6)
        )
    }

    /// 晚间（≥22:00）：排到次日 00:05 的归零刷新。
    func testNextRefreshInEveningGoesToNextMidnight() {
        let refresh = WidgetTimelinePlan.nextRefresh(after: date(hour: 23, minute: 30), calendar: calendar)
        XCTAssertEqual(refresh, date(day: 28, hour: 0, minute: 5))
    }
}
