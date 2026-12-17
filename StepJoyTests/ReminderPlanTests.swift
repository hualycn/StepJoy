// 验证开关、跨天与提前达标时的排期。
// 使用固定日历和时间，避免调用系统通知中心。
// 与计划生成代码使用同一份通知类型。

import XCTest
@testable import StepJoy

@MainActor
final class ReminderPlanTests: XCTestCase {
    private var morning: ReminderPlan {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 9))!
        return ReminderPlan(now: date, calendar: calendar)
    }

    func testThreeDayReminderIsOneShotAndCancellable() throws {
        let plan = morning
        let scheduled = plan.reminders(goal: 6000, today: 0, yesterday: nil) { $0 == .longTimeNoOpen }
        let item = try XCTUnwrap(scheduled.first)
        XCTAssertEqual(scheduled.count, 1)
        XCTAssertFalse(item.repeating)
        XCTAssertEqual(plan.calendar.date(from: item.date), plan.now.addingTimeInterval(3 * 86400))
        XCTAssertTrue(plan.scheduledIDs.contains(item.id))
        XCTAssertTrue(plan.reminders(goal: 6000, today: 0, yesterday: nil) { _ in false }.isEmpty)
    }

    func testMeetingGoalOnlyCancelsTodayAndInactivity() {
        let plan = morning
        let all = plan.reminders(goal: 6000, today: 0, yesterday: 0) { _ in true }
        let earned = plan.reminders(goal: 6000, today: 6000, yesterday: 0) { _ in true }
        XCTAssertEqual(all.filter { $0.type == .eveningGoal }.count, 7)
        XCTAssertEqual(earned.filter { $0.type == .eveningGoal }.count, 6)
        XCTAssertEqual(all.filter { $0.type == .longNoExercise }.count, 7)
        XCTAssertFalse(earned.contains { $0.type == .longNoExercise })
        XCTAssertEqual(Set(all.map(\.id)).subtracting(earned.map(\.id)), Set(plan.cancellations(goal: 6000, today: 6000)))
        XCTAssertEqual(Set(NotificationType.allCases.map(\.settingsKey)).count, 8)
    }
}
