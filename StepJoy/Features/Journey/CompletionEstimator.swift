//
//  CompletionEstimator.swift
//  StepJoy
//
//  职责：线路「预计完成天数」的纯计算与展示文案，独立于视图，便于单测锁定口径。
//  依赖：CompanionProgressCalculator（每步米数常量，步数折算距离用）。
//  被谁使用：RouteTab（线路页顶部统计卡、「选择线路」列表）、OnboardingFlow（引导选线路）、
//           CompletionEstimatorTests。
//

import Foundation

/// 预计完成天数的计算口径：剩余距离 ÷ 近 7 天日均距离，向上取整到整天。
///
/// 日均距离必须与首页「日均」同源（`DailyActivityService.recentAvgDailyDistance`：
/// 7 个自然日合计 ÷ 7，分母恒为 7），否则两个页面会给出互相矛盾的数字。
enum CompletionEstimator {
    /// 剩余距离 ≤ 0：线路已走完。
    static let completedText = "已完成"
    /// 还没有可用的日均数据（例如未授权健康数据 / 最近 7 天没有行进记录）。
    static let insufficientDataText = "积累中"
    /// 预估超过一年：不展示具体天数，避免"999+ 天"这类打击性数字。
    static let overAYearText = "一年+"
    /// 换算方式保留在实现里，测试据此断言边界，避免散落的魔法数字。
    static let maxShownDays = 365

    /// 生成「预计完成」卡片上的展示文案。
    ///
    /// - Parameters:
    ///   - remainingDistance: 剩余距离（米），≤ 0 视为已完成。
    ///   - averageDailyDistance: 近 7 天日均距离（米），≤ 0 视为数据不足。
    /// - Returns: 已完成 / 积累中 / N天 / 一年+。
    static func text(remainingDistance: Double, averageDailyDistance: Double) -> String {
        guard remainingDistance > 0 else { return completedText }
        guard let days = estimateDays(remainingDistance: remainingDistance, dailyDistance: averageDailyDistance) else {
            return insufficientDataText
        }
        guard days <= Double(maxShownDays) else { return overAYearText }
        return "\(Int(days))天"
    }

    // MARK: - 每日距离基准（引导页 / 线路列表的「约 N 天」）

    /// 每日行进距离的来源：决定界面文案要不要写明"按多少估算"。
    enum DailyDistanceSource: Equatable {
        /// 近 7 天日均距离：与首页「日均」同源，最准。
        case average7Days
        /// 昨日步数 × 每步米数：只有步数、还没形成距离日均时的次优来源。
        case yesterdaySteps
        /// 兜底：按 6,000 步/天估算，文案里必须写明。
        case fallback
    }

    /// 「约 N 天」用的每日距离基准。
    struct DailyDistanceBasis {
        /// 每日行进距离（米）。
        let meters: Double
        let source: DailyDistanceSource

        /// true 表示与用户真实数据无关的兜底值，界面要标注"按 6,000 步/天估算"。
        var isFallback: Bool { source == .fallback }
    }

    /// 兜底每日步数：未授权健康数据、也没有任何历史记录时的展示基准。
    static let fallbackStepsPerDay = 6_000

    /// 取每日距离基准：近 7 天日均 > 昨日步数折算 > 6,000 步兜底。
    ///
    /// 三个来源的量纲都是「米/天」：`averageDailyDistance` 直接来自
    /// `DailyActivityService.recentAvgDailyDistance`；步数用 `CompanionProgressCalculator.metersPerStep`
    /// 折算（伙伴推进用的是同一个每步米数，避免两处口径漂移）。
    static func dailyDistanceBasis(
        averageDailyDistance: Double,
        yesterdaySteps: Int?
    ) -> DailyDistanceBasis {
        if averageDailyDistance > 0 {
            return DailyDistanceBasis(meters: averageDailyDistance, source: .average7Days)
        }
        if let yesterdaySteps, yesterdaySteps > 0 {
            return DailyDistanceBasis(
                meters: Double(yesterdaySteps) * CompanionProgressCalculator.metersPerStep,
                source: .yesterdaySteps
            )
        }
        return DailyDistanceBasis(
            meters: Double(fallbackStepsPerDay) * CompanionProgressCalculator.metersPerStep,
            source: .fallback
        )
    }

    /// 线路卡片上的紧凑预估文案：`约 3 天` / `一年+` / `已完成`。
    ///
    /// 与 `text(remainingDistance:averageDailyDistance:)` 共用同一套取整与上限规则，
    /// 只多了"约"字（列表里是预估，不是精确值）。
    /// - Returns: nil 表示无法估算，调用方不要拼接分隔符。
    static func caption(remainingDistance: Double, basis: DailyDistanceBasis) -> String? {
        guard remainingDistance > 0 else { return completedText }
        guard let days = estimateDays(remainingDistance: remainingDistance, dailyDistance: basis.meters) else {
            return nil
        }
        guard days <= Double(maxShownDays) else { return overAYearText }
        return "约 \(Int(days)) 天"
    }

    /// 需要多少天：向上取整到整天，剩余不到一天也按 1 天算（避免"0 天"）。
    /// - Returns: nil 表示无法估算（剩余距离 ≤ 0 或每日距离 ≤ 0）。
    private static func estimateDays(remainingDistance: Double, dailyDistance: Double) -> Double? {
        guard remainingDistance > 0, dailyDistance > 0 else { return nil }
        return max(ceil(remainingDistance / dailyDistance), 1)
    }
}
