//
//  WidgetSnapshot.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：桌面组件渲染所需的全部数据快照（值类型，Codable）。
//  依赖：Foundation。
//  被谁使用：WidgetSnapshotBuilder（App 侧生产）、WidgetSnapshotStore、组件视图与时间线。
//
//  设计约定：
//  - 组件扩展**不读 HealthKit、不写 SwiftData**，只读主 App 写入 App Group 的这一份快照；
//    快照里全部是渲染需要的最终数值，避免两个进程各算一套口径。
//  - 快照带 version：字段演进时旧快照会被判为不兼容并返回 nil（组件退化为空态），不会崩溃。
//  - 快照带 dayStart：组件时间线跨天后据此把「今日」归零（组件不会自己同步健康数据）。
//  - 快照带 isTodayDataFresh：区分"今天走了 0 步"与"今天还不知道"——两者都是 0，
//    但前者可以照实显示，后者只能给占位（见 `hasTodayData(for:)`）。
//

import Foundation

/// 一份完整的组件数据快照。
struct WidgetSnapshot: Codable, Equatable {
    /// 当前快照结构版本。字段增删改后必须自增，旧版本快照会被丢弃。
    static let currentVersion = 3

    var version: Int
    /// 写入快照的时间，只用于刷新节流。
    var generatedAt: Date
    /// 上次读到今日汇总的时间，修改目标、外观或线路不会刷新它。
    var healthReadAt: Date? = nil
    /// 仅在设备或权限明确不可用时为 false。
    var isAuthorized: Bool
    /// 「今日」数据所属的自然日 00:00（本地时区）。
    var dayStart: Date
    /// 「今日」这几个数字是不是**今天读到过**的（App 侧口径见 `DailyActivityService.hasFreshTodayData`）。
    ///
    /// 为什么组件需要这一位：App 在"今天还没读到健康数据"时会把 `today` 写成 0，
    /// 但这个 0 的含义是"还不知道"，不是"今天走了 0 步"。没有这一位，组件只能把未知
    /// 渲染成确定的 0 步——用户早上走了 3,000 步、App 还没被唤醒时，组件会理直气壮地说 0。
    var isTodayDataFresh: Bool
    /// 今日步数与目标。
    var today: TodaySnapshot
    /// 当前线路进度；未选择线路时为 nil。
    var journey: JourneySnapshot?
    /// 当前伙伴；未启用伙伴时为 nil。
    var companion: CompanionSnapshot?
    /// 近 7 天数据（按日期升序，含今天）。
    var weekly: [WeeklyDaySnapshot]
    /// 「换条线路走」组件的行：第一行是当前线路（isCurrent = true），其后是候选线路。
    var routeCandidates: [RouteCandidateSnapshot]
}

/// 今日步数与目标。
struct TodaySnapshot: Codable, Equatable {
    var steps: Int
    var distanceM: Double
    /// 每日步数目标（默认 6000）。
    var goal: Int
    /// 可选以兼容旧快照，跨天后不沿用昨天的临时计划。
    var standardGoal: Int? = nil
    /// 按步数估算的消耗（App 只读取步数与步行距离，不读取能量数据）。
    var kcal: Double
    /// 按步数估算的活动时长（分钟）。
    var activeMinutes: Int

    /// 目标达成率（0...1）；目标非法时为 0。
    var progress: Double {
        guard goal > 0 else { return 0 }
        return min(max(Double(steps) / Double(goal), 0), 1)
    }

    /// 达成率的展示值：超额达成时照实显示（如 124），最多显示三位整数。
    var percentText: String {
        guard goal > 0 else { return "—" }
        return "\(Int((Double(steps) / Double(goal) * 100).rounded()))"
    }

    var isGoalReached: Bool { goal > 0 && steps >= goal }

    /// 距目标还差多少步（已达标为 0）。
    var remainingPercentText: String {
        guard goal > 0 else { return "—" }
        return String(Int((100 * (1 - progress)).rounded()))
    }

    var remainingSteps: Int { max(goal - steps, 0) }
}

/// 当前线路进度（口径与线路页、首页完全一致）。
struct JourneySnapshot: Codable, Equatable {
    var routeName: String
    var routeEmoji: String
    var totalM: Double
    var doneM: Double
    /// 整体完成度 0...1。
    var percent: Double
    var litNodes: Int
    var totalNodes: Int
    /// 当前路段的上一站（未开始/节点不足时为 nil）。
    var fromNode: String?
    var fromEmoji: String?
    /// 当前路段的下一站。
    var toNode: String?
    var toEmoji: String?
    var segmentDoneM: Double
    var segmentTotalM: Double
    /// 距下一站还有多远。
    var remainingToNextM: Double
    /// 距终点还有多远。
    var remainingToEndM: Double
    /// 近 7 天日均距离（米），用于「预计完成」文案。
    var averageDailyM: Double
    /// 是否已走完整条线路。
    var isFinished: Bool

    /// 段内进度 0...1。
    var segmentProgress: Double {
        guard segmentTotalM > 0 else { return isFinished ? 1 : 0 }
        return min(max(segmentDoneM / segmentTotalM, 0), 1)
    }

    /// 「预计完成」文案，复用 App 内同一口径（CompletionEstimator 的纯计算）。
    var estimatedFinishText: String {
        guard !isFinished else { return "已完成" }
        guard averageDailyM > 0, remainingToEndM > 0 else { return "积累中" }
        let days = Int(ceil(remainingToEndM / averageDailyM))
        guard days <= 365 else { return "一年+" }
        return "\(max(days, 1))天"
    }
}

/// 伙伴相对位置。
struct CompanionSnapshot: Codable, Equatable {
    var name: String
    var emoji: String
    /// 带符号的差距（正数 = 伙伴领先，负数 = 你领先），单位米。
    var gapM: Double
    /// 伙伴在当前线路上的位置（米）。
    var distanceM: Double
    /// 你在当前线路上的位置（米）。
    var userDistanceM: Double
    /// 当前线路总长（米），用于把双方位置换算成 0...1 的位置比例；线路未知时为 0。
    var routeTotalM: Double
    /// 按「性格 + 场景 + 自然日」稳定挑选的一句台词（同一天内不会变）。
    var dialogue: String

    /// 伙伴是否领先（含并驾齐驱）。
    var isCompanionAhead: Bool { gapM > 0 }

    /// 差距文案，例如「领先你 1.2 km」「你领先 320 m」。
    var gapText: String {
        let distance = abs(gapM)
        if distance < 50 { return "并驾齐驱" }
        let value = Formatters.distance(distance)
        return gapM > 0 ? "领先你 \(value)" : "你领先 \(value)"
    }

    /// 状态短语（组件里的大字下方一行）。
    var stateText: String {
        let distance = abs(gapM)
        if distance < 50 { return "你们并排了" }
        if gapM > 0 {
            return distance < 1000 ? "它就在前面不远" : "它在前面等你追"
        }
        return distance < 1000 ? "它就在你身后" : "你已经拉开一段"
    }
}

/// 近 7 天的一天。
struct WeeklyDaySnapshot: Codable, Equatable, Identifiable {
    var date: Date
    var steps: Int
    var distanceM: Double

    var hasData = true
    var id: Date { date }
}

/// 「换条线路走」组件的一行。
struct RouteCandidateSnapshot: Codable, Equatable, Identifiable {
    var routeID: UUID
    var name: String
    var emoji: String
    /// 完成度 0...1。
    var percent: Double
    var isCurrent: Bool

    var id: UUID { routeID }
}

// MARK: - 跨天归零

extension WidgetSnapshot {
    /// `date` 这一刻，「今日步数」这几个数字能不能照实显示。
    ///
    /// 两个条件缺一不可：
    /// 1. 数字属于 `date` 这一天（`dayStart` 同一天）——否则它们已经在 `resolved` 里被归零；
    /// 2. App 今天确实读到过（`isTodayDataFresh`）——否则那个 0 只是"还没读到"。
    ///
    /// 组件不读健康数据，所以判为不可信时只能给占位 + 「上次同步 …」，
    /// 绝不能把占位用的 0 当成"今天走了 0 步"显示出去（口径与 App 首页的 `hasFreshTodayData` 一致）。
    func hasTodayData(for date: Date, calendar: Calendar = .current) -> Bool {
        isTodayDataFresh && calendar.isDate(date, inSameDayAs: dayStart)
    }

    /// 时间线条目落在新的一天时，把「今日」部分归零。
    ///
    /// 组件不联网、不读健康数据，跨天后不可能自己知道今天走了多少。
    /// 与其显示"昨天步数 + 今天日期"的错误组合，不如先把数字清掉，
    /// 等用户下次打开 App（或系统刷新时间线拿到新快照）再显示真实数字。
    ///
    /// 注意：归零后的 0 是**占位值**，不是"今天走了 0 步"。视图必须再用
    /// `hasTodayData(for:)` 判断该不该把数字显示出来；这里同时把
    /// `isTodayDataFresh` 置为 false，让"这份快照没有可用的今日数据"只有一个判断口径。
    func resolved(entryDate: Date, calendar: Calendar = .current) -> WidgetSnapshot {
        guard !calendar.isDate(entryDate, inSameDayAs: dayStart) else { return self }
        var copy = self
        copy.today = TodaySnapshot(steps: 0, distanceM: 0, goal: today.standardGoal ?? today.goal, kcal: 0, activeMinutes: 0)
        copy.isTodayDataFresh = false
        copy.weekly = Self.week(weekly, ending: entryDate, calendar: calendar)
        return copy
    }

    static func week(_ days: [WeeklyDaySnapshot], ending date: Date, calendar: Calendar) -> [WeeklyDaySnapshot] {
        guard !days.isEmpty else { return [] }
        let today = calendar.startOfDay(for: date)
        return (-6...0).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            return days.first { calendar.isDate($0.date, inSameDayAs: day) }
                ?? WeeklyDaySnapshot(date: day, steps: 0, distanceM: 0, hasData: false)
        }
    }
}
