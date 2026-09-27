//
//  CompanionGap.swift
//  StepJoy
//
//  职责：用户与伙伴的「差距」口径唯一真源——并驾齐驱阈值、谁在前、领先/落后文案。
//       此前这个 50 米阈值散落在 OvertakeDetector、CompanionDialogueEngine、GapIndicator、
//       HomeTab、CompanionTab 五处，改一处必忘其他，导致"什么时候算并驾齐驱"各处可能不一致。
//  依赖：Formatters。
//  被谁使用：HomeTab、CompanionTab、CompanionDialogueEngine、OvertakeDetector。
//

import Foundation

enum CompanionGap {
    /// 差距小于该值（米）视为「并驾齐驱」：超越判定、对话场景、界面文案共用同一阈值。
    static let closeRaceThreshold: Double = 50

    /// 谁在前。
    enum Side {
        case user
        case companion
        case tied
    }

    struct State {
        let userDistance: Double
        let companionDistance: Double
        /// 带符号差距：正数表示用户领先。
        let signedGap: Double
        /// 差距绝对值。
        let distance: Double
        let side: Side

        var isCloseRace: Bool { side == .tied }
        var isUserAhead: Bool { side == .user }
    }

    static func state(userDistance: Double, companionDistance: Double) -> State {
        let signedGap = userDistance - companionDistance
        let distance = abs(signedGap)
        let side: Side
        if distance < closeRaceThreshold {
            side = .tied
        } else {
            side = signedGap > 0 ? .user : .companion
        }
        return State(
            userDistance: userDistance,
            companionDistance: companionDistance,
            signedGap: signedGap,
            distance: distance,
            side: side
        )
    }

    /// 首页数据块用的短文案（站在"你"的视角）：并驾齐驱 / 领先 1.2 km / 落后 320 m。
    static func text(_ state: State) -> String {
        switch state.side {
        case .tied:
            return "并驾齐驱"
        case .user:
            return "领先 \(Formatters.distance(state.distance))"
        case .companion:
            return "落后 \(Formatters.distance(state.distance))"
        }
    }

    /// 以「你」为主语的完整文案（伙伴页与无障碍播报用）。
    static func fullText(_ state: State, companionName: String) -> String {
        switch state.side {
        case .tied:
            return "并驾齐驱"
        case .user:
            return "你领先 \(Formatters.distance(state.distance))"
        case .companion:
            return "\(companionName)领先 \(Formatters.distance(state.distance))"
        }
    }
}

/// 对比轨迹的取值窗口（纯展示刻度计算，不含业务判断）。
///
/// 长线路上"绝对位置刻度"会把差距压扁：例如 2140 km 的线路上相差 100 km 只占约 4.7% 的条宽，
/// 两个圆点会重叠成一个。因此这里做两级刻度——差距小于全程 10% 时自动放大到两人所在的局部窗口。
/// 原先放在 GapIndicator.swift 里，但那个视图已经没人使用（伙伴页用的是自己的对比卡），
/// 于是把这段仍需复用的纯计算挪到模型层。
struct GapTrackWindow {
    /// 窗口起点（米）
    let start: Double
    /// 窗口终点（米）
    let end: Double
    /// 线路全程（米）
    let totalDistance: Double
    /// 是否处于放大状态
    let isZoomed: Bool

    var span: Double { max(end - start, 1) }

    /// 把里程换算为窗口内的 0~1 比例。
    func ratio(for distance: Double) -> Double {
        min(max((distance - start) / span, 0), 1)
    }

    /// - Parameters:
    ///   - zoomThreshold: 差距占全程比例低于该值时启用放大
    ///   - minimumMargin: 差距很小时仍要保留的左右留白（米），保证圆点不重叠
    static func make(
        userDistance: Double,
        companionDistance: Double,
        totalDistance: Double,
        zoomThreshold: Double = 0.1,
        minimumMargin: Double = 250
    ) -> GapTrackWindow {
        let total = max(totalDistance, 1)
        let lower = min(userDistance, companionDistance)
        let upper = max(userDistance, companionDistance)
        let gap = upper - lower

        let whole = GapTrackWindow(start: 0, end: total, totalDistance: total, isZoomed: false)
        guard gap / total < zoomThreshold else { return whole }

        // 两侧各留 0.6 倍差距的留白 → 两个标记稳定落在窗口的约 27% 与 73% 处。
        let margin = max(gap * 0.6, minimumMargin)
        var start = lower - margin
        var end = upper + margin

        // 平移进 [0, total]，保持窗口跨度不变（贴近起点/终点时不放大到线路之外）。
        if start < 0 {
            end -= start
            start = 0
        }
        if end > total {
            start -= (end - total)
            end = total
        }
        start = max(start, 0)

        // 窗口已经覆盖整条线路时没有放大意义，回落到整体刻度。
        guard end - start < total else { return whole }
        return GapTrackWindow(start: start, end: end, totalDistance: total, isZoomed: true)
    }
}
