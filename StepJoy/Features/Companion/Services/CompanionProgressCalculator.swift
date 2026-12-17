//
//  CompanionProgressCalculator.swift
//  StepJoy
//
//  职责：伙伴进度计算引擎——伙伴位置的读取（直接取落库位置）、今日/逐日目标解析、
//       以及"实际运动 = 目标 × 每步米数 × 该段落在 6:00–22:00 内的时长比例"的结算算式。
//  依赖：Companion、CompanionRouteProgress、Route。
//  被谁使用：CompanionProgressService（结算）、UI 层（展示口径）、单元测试。
//
//  关键常量：每步 0.7 米，活跃窗口 6:00–22:00（16 小时 = 960 分钟）。
//  注：这里不再按时间投影位置，也不再在影子模式读不到数据时回退性格默认强度——
//      位置由 CompanionProgressService.settle 落库，读不到数据就是不运动（目标 0）。
//

import Foundation

struct CompanionProgressCalculator {
    // MARK: - 常量

    /// 伙伴活跃时段开始小时（6:00）
    static let activeStartHour = 6
    /// 伙伴活跃时段结束小时（22:00）
    static let activeEndHour = 22
    /// 活跃时段总分钟数（960）
    static let activeMinutesPerDay = (activeEndHour - activeStartHour) * 60
    /// 每步约 0.7 米
    static let metersPerStep = 0.7

    /// 活跃时段显示文本
    static var activeTimeText: String {
        "\(Self.activeStartHour):00-\(Self.activeEndHour):00"
    }

    // MARK: - 位置读取

    /// 伙伴在这条线路上的当前位置（米）：直接取结算落库的 `totalDistance`，不再按时间投影。
    func currentDistance(routeProgress: CompanionRouteProgress?, route: Route) -> Double {
        guard let routeProgress else { return 0 }
        return min(max(routeProgress.totalDistance, 0), max(route.totalDistance, 0))
    }

    // MARK: - 目标解析

    /// 今日目标步数。
    ///
    /// - 固定节奏：伙伴自己的 `dailySteps`；
    /// - 影子模式：用户**前一天**的步数；前一天没读到记录（nil）时目标为 0，当天伙伴休息。
    ///   这里刻意不回退到性格默认强度：读不到数据就休息，数据到齐后由结算当天重算一次。
    func todayTargetSteps(for companion: Companion, userYesterdaySteps: Int?) -> Int {
        switch companion.mode {
        case .fixed:
            return max(companion.dailySteps, 0)
        case .shadow:
            return max(userYesterdaySteps ?? 0, 0)
        }
    }

    /// 某个自然日应计入的整日目标步数（跨天逐日结清用）。
    ///
    /// 与当天展示口径一致：第 D 天走的是用户在 **D−1** 那天走的步数；
    /// 读不到记录时该天目标为 0（伙伴休息）。
    /// - Parameter userStepsForDay: 查某一天用户实际步数的闭包；nil（没读到）时按 0 计。
    func fullDayTargetSteps(
        for companion: Companion,
        day: Date,
        userStepsForDay: ((Date) -> Int?)? = nil
    ) -> Int {
        switch companion.mode {
        case .fixed:
            return max(companion.dailySteps, 0)
        case .shadow:
            let calendar = Calendar.current
            let sourceDay = calendar.date(byAdding: .day, value: -1, to: day) ?? day
            return max(userStepsForDay?(sourceDay) ?? 0, 0)
        }
    }

    // MARK: - 实际运动量

    /// 一段时间的实际运动量（米）= 目标步数 × 0.7 × 该段落在 6:00–22:00 内的时长比例。
    func accruedMeters(targetSteps: Int, from start: Date, to end: Date) -> Double {
        guard targetSteps > 0, end > start else { return 0 }
        return Double(targetSteps) * Self.metersPerStep * activeWindowRatio(from: start, to: end)
    }

    /// 跨天结清：把 [start, end) 按自然日切开，逐日按"该日自己的目标"结算后求和。
    ///
    /// 为什么要逐日：影子模式下每一天的目标跟着用户前一天的实际步数走，不能拿同一个档位乘天数。
    /// - Parameter targetStepsForDay: 给定自然日（当天 00:00），返回该日的目标步数。
    func accruedMetersAcrossDays(
        from start: Date,
        to end: Date,
        targetStepsForDay: (Date) -> Int
    ) -> Double {
        guard end > start else { return 0 }
        let calendar = Calendar.current
        var total = 0.0
        var day = calendar.startOfDay(for: start)
        while day < end {
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            let segmentStart = max(day, start)
            let segmentEnd = min(nextDay, end)
            if segmentEnd > segmentStart {
                total += accruedMeters(
                    targetSteps: targetStepsForDay(day),
                    from: segmentStart,
                    to: segmentEnd
                )
            }
            day = nextDay
        }
        return total
    }

    /// [start, end) 落在 6:00–22:00 活跃窗口内的时长比例（分母恒为 960 分钟；跨天会逐日累加）。
    ///
    /// 今日段的比例天然落在 0–1；跨天段的返回值可以大于 1（如整整两天 = 2）。
    func activeWindowRatio(from start: Date, to end: Date) -> Double {
        guard end > start else { return 0 }
        let calendar = Calendar.current
        var activeMinutes = 0.0
        var day = calendar.startOfDay(for: start)
        while day < end {
            guard let windowStart = calendar.date(byAdding: .hour, value: Self.activeStartHour, to: day),
                  let windowEnd = calendar.date(byAdding: .hour, value: Self.activeEndHour, to: day),
                  let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            let overlapStart = max(start, windowStart)
            let overlapEnd = min(end, windowEnd)
            if overlapEnd > overlapStart {
                activeMinutes += overlapEnd.timeIntervalSince(overlapStart) / 60
            }
            day = nextDay
        }
        return activeMinutes / Double(Self.activeMinutesPerDay)
    }
}
