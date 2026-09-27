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

    private func snapshot(dayStart: Date, steps: Int = 7412) -> WidgetSnapshot {
        WidgetSnapshot(
            version: WidgetSnapshot.currentVersion,
            generatedAt: dayStart.addingTimeInterval(20 * 3600),
            isAuthorized: true,
            dayStart: dayStart,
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

    /// 跨天条目必须把今日归零。
    func testResolvedZerosTodayAfterMidnight() {
        let dayStart = calendar.startOfDay(for: date(hour: 10))
        let snapshot = snapshot(dayStart: dayStart)

        let nextDay = snapshot.resolved(entryDate: date(day: 28, hour: 0), calendar: calendar)

        XCTAssertEqual(nextDay.today.steps, 0)
        XCTAssertEqual(nextDay.today.distanceM, 0, accuracy: 0.001)
        XCTAssertEqual(nextDay.today.kcal, 0, accuracy: 0.001)
        XCTAssertEqual(nextDay.today.goal, 6000, "目标与线路信息保留")
        XCTAssertEqual(nextDay.dayStart, snapshot.dayStart)
    }

    /// 同一天内不改数字（否则每次时间线刷新都会把步数抹掉）。
    func testResolvedKeepsTodayWithinSameDay() {
        let dayStart = calendar.startOfDay(for: date(hour: 10))
        let snapshot = snapshot(dayStart: dayStart)

        let sameDay = snapshot.resolved(entryDate: date(hour: 22), calendar: calendar)

        XCTAssertEqual(sameDay.today.steps, 7412)
    }

    /// 下次系统兜底刷新在次日 00:05。
    func testNextRefreshIsAfterMidnight() {
        let refresh = WidgetTimelinePlan.nextRefresh(after: date(hour: 10), calendar: calendar)
        XCTAssertEqual(refresh, date(day: 28, hour: 0, minute: 5))
    }

    /// 陈旧判断：超过 24 小时没更新才算陈旧。
    func testStaleFlag() {
        let dayStart = calendar.startOfDay(for: date(hour: 10))
        let snapshot = snapshot(dayStart: dayStart)
        // 陈旧是按「生成时间」算的，不是按自然日：20:00 写入的快照，第二天 19:00 还算新鲜。
        let generated = snapshot.generatedAt
        XCTAssertFalse(snapshot.isStale(at: generated.addingTimeInterval(23 * 3600)))
        XCTAssertTrue(snapshot.isStale(at: generated.addingTimeInterval(25 * 3600)))
    }
}
