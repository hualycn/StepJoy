//
//  CompanionMoodEngine.swift
//  StepJoy
//
//  职责：伙伴心情引擎（根据用户与伙伴的相对位置计算心情：领先开心/落后沮丧/差距小平静）。
//  依赖：CompanionMood。
//  被谁使用：ViewModel、UI 层。
//

import Foundation

/// 伙伴心情引擎。
///
/// 设计原则：心情只做正向激励，不因为用户走得快而"难过"。
/// - 用户领先：伙伴兴奋地加速追赶（happy）。
/// - 伙伴领先或并驾齐驱：伙伴平稳陪跑（neutral）。
/// 这样"今天走得更多"永远是好消息，避免运动激励类产品出现反向激励。
struct CompanionMoodEngine {

    /// 心情切换阈值（米）：差距超过此值才切换心情，避免频繁翻转。
    private let moodThreshold: Double = 2000

    /// 根据用户与伙伴的相对位置计算心情。
    /// - Parameters:
    ///   - userDistance: 用户已行进距离
    ///   - companionDistance: 伙伴已行进距离
    /// - Returns: 伙伴心情
    func calculateMood(userDistance: Double, companionDistance: Double) -> CompanionMood {
        let gap = userDistance - companionDistance

        // 用户领先超过阈值：伙伴不服气地加速追赶，情绪是兴奋的，不是沮丧的。
        if gap > moodThreshold {
            return .happy
        }
        // 伙伴领先或双方贴着走：伙伴平稳陪跑/在前面探路。
        return .neutral
    }

    /// 心情描述文案。
    /// - Parameter gap: 用户领先距离（米，正数=用户领先）；不传时只按心情给通用文案。
    func moodDescription(_ mood: CompanionMood, companionName: String, gap: Double? = nil) -> String {
        if let gap, mood != .happy {
            if gap < -moodThreshold {
                return "\(companionName) 跑在前面帮你探路，快追上去！"
            }
            return "\(companionName) 状态平稳，和你并驾齐驱。"
        }
        switch mood {
        case .happy:
            return "\(companionName) 被你拉开了不少，正兴奋地加速追你！"
        case .neutral:
            return "\(companionName) 状态平稳，和你并驾齐驱。"
        case .sad:
            return "\(companionName) 正在慢慢走，等你一起出发。"
        }
    }
}
