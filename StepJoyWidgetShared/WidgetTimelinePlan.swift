//
//  WidgetTimelinePlan.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：组件时间线的条目规划（当前 / 当天 22:00 / 次日 00:00 归零 + 下次刷新时间）。
//  依赖：Foundation、WidgetSnapshot。
//  被谁使用：组件 TimelineProvider、单元测试。
//
//  为什么不用"每次按最小间隔请求刷新"：WidgetKit 每天的刷新额度有限（约 40–70 次），
//  步数这类数据靠主 App 同步后主动 reload，时间线只负责兜住两个时间点：
//  晚间的文案切换与跨天的归零。
//

import Foundation

/// 一条时间线条目的规划。
struct WidgetTimelineEntryPlan: Equatable {
    /// 条目生效时间。
    let date: Date
    /// 是否处于晚间（22:00 之后）：影响文案与配色。
    let isEvening: Bool
    /// 条目日期是否已经跨过了快照里的「今天」：需要按 0 步渲染。
    let isNewDay: Bool
}

/// 时间线规划（纯函数，便于单测）。
enum WidgetTimelinePlan {
    /// 晚间文案切换时间（22:00）。
    static let eveningHour = 22

    /// 生成时间线条目：当前 →（若今天 22:00 还没到）今天 22:00 → 次日 00:00。
    ///
    /// - Parameters:
    ///   - now: 当前时间。
    ///   - snapshot: 已写入的快照（nil 表示还没有数据，此时不判断跨天）。
    ///   - calendar: 日历（测试注入固定时区）。
    static func entries(now: Date, snapshot: WidgetSnapshot?, calendar: Calendar = .current) -> [WidgetTimelineEntryPlan] {
        var plans: [WidgetTimelineEntryPlan] = [plan(for: now, snapshot: snapshot, calendar: calendar)]

        if let evening = calendar.date(bySettingHour: eveningHour, minute: 0, second: 0, of: now),
           evening > now {
            plans.append(plan(for: evening, snapshot: snapshot, calendar: calendar, isEvening: true))
        }

        if let midnight = nextMidnight(after: now, calendar: calendar) {
            plans.append(plan(for: midnight, snapshot: snapshot, calendar: calendar))
        }

        return plans
    }

    /// 下一次系统兜底刷新时间：次日 00:05（避开整点的系统繁忙时段）。
    static func nextRefresh(after date: Date, calendar: Calendar = .current) -> Date {
        guard let midnight = nextMidnight(after: date, calendar: calendar) else {
            return date.addingTimeInterval(3600)
        }
        return midnight.addingTimeInterval(5 * 60)
    }

    /// 次日 00:00。
    static func nextMidnight(after date: Date, calendar: Calendar = .current) -> Date? {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))
    }

    private static func plan(
        for date: Date,
        snapshot: WidgetSnapshot?,
        calendar: Calendar,
        isEvening: Bool? = nil
    ) -> WidgetTimelineEntryPlan {
        let evening = isEvening ?? (calendar.component(.hour, from: date) >= eveningHour)
        let isNewDay: Bool
        if let snapshot {
            isNewDay = !calendar.isDate(date, inSameDayAs: snapshot.dayStart)
        } else {
            isNewDay = false
        }
        return WidgetTimelineEntryPlan(date: date, isEvening: evening, isNewDay: isNewDay)
    }
}
