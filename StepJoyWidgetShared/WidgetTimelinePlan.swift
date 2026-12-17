//
//  WidgetTimelinePlan.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：组件时间线的条目规划（当前 / 当天 22:00 / 次日 00:00 归零 + 下次刷新时间）。
//  依赖：Foundation、WidgetSnapshot。
//  被谁使用：组件 TimelineProvider、单元测试。
//
//  刷新策略：步数这类数据靠主 App 同步后主动 reload，但 WidgetKit 的每日额度（约 40–70 次）
//  会把超出部分安静地丢掉——一次被丢就要等到次日 00:05，用户看到的是"走了好多步、组件还是老数字"。
//  所以时间线自己也要按节奏回来重读快照当兜底：白天（6:00–22:00）每 30 分钟一次，
//  凌晨排到当天 6:00，晚间排到次日 00:05。这样任何一次主动刷新被丢，组件最多滞后一个兜底间隔。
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
    /// 白天兜底刷新的时段与间隔（6:00–22:00 每 30 分钟）。
    static let fallbackStartHour = 6
    static let fallbackEndHour = 22
    static let fallbackInterval: TimeInterval = 30 * 60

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

    /// 下一次让系统回来重读快照的时间（组件只读快照，这是它唯一的自愈手段）。
    ///
    /// 为什么不能只靠主 App 的主动刷新：WidgetKit 每天的刷新额度有限，超出额度的 reload 请求会被丢掉，
    /// 而组件自己没有别的机会再读一次快照（时间线条目里的数据是生成时间线那一刻的快照，不会变）。
    /// 因此按"主 App 主动刷新 + 时间线兜底"两条腿走路：
    /// - 白天（6:00–22:00）：距现在 30 分钟后再读一次；
    /// - 晚间（≥22:00）：排到次日 00:05 的归零刷新（避开整点的系统繁忙时段）；
    /// - 凌晨（<6:00）：排到当天 6:00，白天开始时立刻对齐一次。
    ///
    /// 返回的是"最早可以刷新"的时间，系统可能再按自己的额度推迟。
    static func nextRefresh(after date: Date, calendar: Calendar = .current) -> Date {
        guard let midnight = nextMidnight(after: date, calendar: calendar) else {
            return date.addingTimeInterval(fallbackInterval)
        }
        let midnightRefresh = midnight.addingTimeInterval(5 * 60)
        let startOfDay = calendar.startOfDay(for: date)
        let fallbackStart = calendar.date(byAdding: .hour, value: fallbackStartHour, to: startOfDay) ?? startOfDay
        let fallbackEnd = calendar.date(byAdding: .hour, value: fallbackEndHour, to: startOfDay) ?? midnight

        if date < fallbackStart { return min(fallbackStart, midnightRefresh) }
        if date >= fallbackEnd { return midnightRefresh }
        // 白天：30 分钟后再来一次，但不越过 22:00（22:00 之后交给晚间/次日归零那次）。
        return min(date.addingTimeInterval(fallbackInterval), fallbackEnd)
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
