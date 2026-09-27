//
//  OvertakeDetector.swift
//  StepJoy
//
//  职责：超越事件检测器（50m 防抖，避免频繁翻转），记录超越历史。
//  依赖：OvertakeEvent、Companion、Route。
//  被谁使用：CompanionProgressService（检测结果落库/发通知由其负责）。
//

import Foundation
import SwiftData

/// 超越检测结果。
struct OvertakeResult {
    let isNewOvertake: Bool
    let type: OvertakeType?
    let userDistance: Double
    let companionDistance: Double
}

/// 超越检测器。
struct OvertakeDetector {

    /// 防抖阈值（米）：差距超过此值才算正式超越。
    /// 与界面「并驾齐驱」共用同一阈值，避免"界面说并驾齐驱、却弹出超越特效"。
    private let debounceThreshold: Double = CompanionGap.closeRaceThreshold

    /// 检测是否发生新的超越事件。
    ///
    /// 返回值的 `type` 始终是"当前领先者"（差距在防抖阈值内时除外，那时为 nil），
    /// 即使 `isNewOvertake == false` 也有意义：调用方（CompanionProgressService）用它落库基准。
    /// 基准必须持久化，否则首次判定永远建立不了基准，超越功能会整体失效。
    /// - Parameters:
    ///   - userDistance: 用户当前距离
    ///   - companionDistance: 伙伴当前距离
    ///   - lastKnownLeader: 上一次记录的领先者（nil 表示初始状态）
    /// - Returns: 超越检测结果
    func detect(
        userDistance: Double,
        companionDistance: Double,
        lastKnownLeader: OvertakeType?
    ) -> OvertakeResult {
        let gap = userDistance - companionDistance

        // 差距在防抖阈值内，不判定超越
        guard abs(gap) > debounceThreshold else {
            return OvertakeResult(
                isNewOvertake: false,
                type: nil,
                userDistance: userDistance,
                companionDistance: companionDistance
            )
        }

        let currentLeader: OvertakeType = gap > 0 ? .userOvertakes : .companionOvertakes

        // 领先者发生变化，判定为新超越
        if let last = lastKnownLeader, last != currentLeader {
            return OvertakeResult(
                isNewOvertake: true,
                type: currentLeader,
                userDistance: userDistance,
                companionDistance: companionDistance
            )
        }

        // 首次判定（无历史记录）
        if lastKnownLeader == nil {
            return OvertakeResult(
                isNewOvertake: false,
                type: currentLeader,
                userDistance: userDistance,
                companionDistance: companionDistance
            )
        }

        return OvertakeResult(
            isNewOvertake: false,
            type: currentLeader,
            userDistance: userDistance,
            companionDistance: companionDistance
        )
    }

}
