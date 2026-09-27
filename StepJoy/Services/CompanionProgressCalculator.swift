//
//  CompanionProgressCalculator.swift
//  StepJoy
//
//  职责：伙伴进度计算引擎（固定节奏 / 影子模式），按活跃时段 6:00-22:00 渐进推进。
//       进度按线路隔离：历史累计与今日渐进都取自该线路自己的进度记录。
//  依赖：Companion、CompanionRouteProgress、Route、HealthKit 历史数据。
//  被谁使用：MainViewModel（或 Tab 化后的 ViewModel）、UI 层。
//

import Foundation

struct CompanionProgressCalculator {
    // MARK: - 常量

    /// 伙伴活跃时段开始小时（6:00）
    static let activeStartHour = 6
    /// 伙伴活跃时段结束小时（22:00）
    static let activeEndHour = 22
    /// 活跃时段总分钟数
    static let activeMinutesPerDay = (activeEndHour - activeStartHour) * 60
    /// 每步约 0.7 米
    static let metersPerStep = 0.7

    /// 活跃时段显示文本
    static var activeTimeText: String {
        "\(Self.activeStartHour):00-\(Self.activeEndHour):00"
    }

    /// 计算伙伴在指定线路、指定时间的累计距离（米）。
    /// - Parameters:
    ///   - companion: 伙伴
    ///   - routeProgress: 伙伴在该线路的历史累计进度（之前完整天数的累计）
    ///   - route: 当前线路
    ///   - date: 计算时间点
    ///   - userYesterdaySteps: 用户昨天的步数（影子模式用，固定模式传 nil）
    /// - Returns: 伙伴累计距离（米），不超过线路总长
    ///
    /// 进度按线路隔离：历史累计与今日渐进都只取该线路自己的进度记录。
    /// - Parameter routeProgress: 该线路（且是该伙伴）的进度记录；传 nil 表示伙伴尚未在这条线路上起步，
    ///   距离为 0（起步时由 CompanionProgressService 建立记录并写入起步时刻）。
    func currentDistance(
        for companion: Companion,
        routeProgress: CompanionRouteProgress?,
        route: Route,
        at date: Date = .now,
        userYesterdaySteps: Int? = nil
    ) -> Double {
        guard let routeProgress else { return 0 }

        let baseDistance = routeProgress.totalDistance
        let todayTargetSteps = todayTargetSteps(for: companion, userYesterdaySteps: userYesterdaySteps)
        let todayProgressRatio = activeTimeRatio(at: date, routeStartedAt: routeProgress.startedAt)
        let todayDistance = Double(todayTargetSteps) * Self.metersPerStep * todayProgressRatio
        let total = baseDistance + todayDistance
        return min(total, route.totalDistance)
    }

    /// 今日目标步数。
    ///
    /// 影子模式下取"用户昨天步数"；昨天取不到、或昨天是 0 步时，回退到该伙伴性格的默认强度。
    /// 为什么把 0 也当无数据：周数据兜底是 `DailyStepRecord(steps: 0)`（取数失败时的占位），
    /// 若把 0 当成真实步数，伙伴当天会原地不动，看起来像"卡住了"。
    func todayTargetSteps(for companion: Companion, userYesterdaySteps: Int? = nil) -> Int {
        switch companion.mode {
        case .fixed:
            return companion.dailySteps
        case .shadow:
            guard let steps = userYesterdaySteps, steps > 0 else {
                return companion.personality.defaultDailySteps
            }
            return steps
        }
    }

    /// 指定自然日应计入的整日步数（跨天补齐用）。
    ///
    /// 与当天展示口径保持一致：`currentDistance` 在时间点 t 用的是"昨天(t)"的步数，
    /// 因此补齐第 D 天时应取用户在 D 的前一天走的步数；取不到时回退默认强度。
    /// - Parameter userStepsForDay: 查某一天用户实际步数的闭包；nil 或查不到时返回 nil。
    func fullDayTargetSteps(
        for companion: Companion,
        day: Date,
        userStepsForDay: ((Date) -> Int?)? = nil
    ) -> Int {
        switch companion.mode {
        case .fixed:
            return companion.dailySteps
        case .shadow:
            let calendar = Calendar.current
            let sourceDay = calendar.date(byAdding: .day, value: -1, to: day) ?? day
            guard let steps = userStepsForDay?(sourceDay), steps > 0 else {
                return companion.personality.defaultDailySteps
            }
            return steps
        }
    }

    /// 当前时间在活跃时段中的比例（0-1）。
    /// - Parameter routeStartedAt: 伙伴在这条线路上的起步时刻。仅当它落在 `date` 当天时才生效：
    ///   起步时刻晚于当天 6:00 时，今日渐进从起步那一刻起算，因此刚跨上的全新线路显示为 0，
    ///   不会凭空带上当天已经过去的那段进度；传 nil（旧记录）或早于当天时按当天 6:00 起算。
    func activeTimeRatio(at date: Date, routeStartedAt: Date? = nil) -> Double {
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: date)
        let activeStart = calendar.date(byAdding: .hour, value: Self.activeStartHour, to: dayStart) ?? dayStart
        let elapsedStart = max(activeStart, routeStartedAt ?? activeStart)
        let elapsedMinutes = date.timeIntervalSince(elapsedStart) / 60
        let clamped = max(0, min(elapsedMinutes, Double(Self.activeMinutesPerDay)))
        return clamped / Double(Self.activeMinutesPerDay)
    }

}
