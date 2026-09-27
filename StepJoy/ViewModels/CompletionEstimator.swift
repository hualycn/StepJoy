//
//  CompletionEstimator.swift
//  StepJoy
//
//  职责：线路「预计完成天数」的纯计算与展示文案，独立于视图，便于单测锁定口径。
//  依赖：无。
//  被谁使用：RouteTab（线路页顶部统计卡）、MainViewModelTests / CompletionEstimatorTests。
//

import Foundation

/// 预计完成天数的计算口径：剩余距离 ÷ 近 7 天日均距离，向上取整到整天。
///
/// 日均距离必须与首页「日均」同源（`MainViewModel.recentAvgDailyDistance`：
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
        guard averageDailyDistance > 0 else { return insufficientDataText }
        let days = ceil(remainingDistance / averageDailyDistance)
        guard days <= Double(maxShownDays) else { return overAYearText }
        // 剩余不到一天也按 1 天展示，避免出现"0天"。
        return "\(Int(max(days, 1)))天"
    }
}
