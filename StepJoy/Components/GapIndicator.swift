//
//  GapIndicator.swift
//  StepJoy
//
//  职责：用户与伙伴的位置差距指示器（横向进度轴 + 双标记 + 差距文字）。
//  关键设计：长线路上"绝对位置刻度"会把差距压扁——例如 2140 km 的线路上相差 100 km
//       只占约 4.7% 的条宽，两个圆点会重叠成一个。因此这里用 GapTrackWindow 做两级刻度：
//       · 差距 ≥ 全程 10%：按整条线路显示（此时两个标记天然分得开）；
//       · 差距 < 全程 10%：自动放大到两人所在的局部窗口，两端刻度改成窗口里程，
//         让"今天被反超 3 km"这类小差距也能看清。
//       放大状态本身不额外加徽标提示（用户看到"不知道放大了什么"的困惑），
//       只由底部的"窗口起止里程 + 全程里程"说明当前显示范围。
//  依赖：Theme、Formatters。
//  被谁使用：HomeTab（首页线路卡）。
//

import SwiftUI

/// 对比轨迹的取值窗口（纯展示刻度计算，不含业务判断）。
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

struct GapIndicator: View {
    let routeTotalDistance: Double
    let userDistance: Double
    let companionDistance: Double
    let companionName: String
    /// 点击展开详情的回调
    var onTap: (() -> Void)? = nil

    /// 标记留白：保证 0% / 100% 处的圆点不会被轨迹两端裁掉。
    private let trackInset: CGFloat = 12

    private var gap: Double {
        abs(userDistance - companionDistance)
    }

    private var userAhead: Bool {
        userDistance > companionDistance
    }

    private var window: GapTrackWindow {
        GapTrackWindow.make(
            userDistance: userDistance,
            companionDistance: companionDistance,
            totalDistance: routeTotalDistance
        )
    }

    private var userRatio: Double { window.ratio(for: userDistance) }
    private var companionRatio: Double { window.ratio(for: companionDistance) }

    var body: some View {
        // 只有传入了点击回调才是可点卡片；否则不显示箭头，避免出现点了没反应的假入口。
        if let onTap {
            Button(action: onTap) {
                card(showsDisclosure: true)
            }
            .buttonStyle(.plain)
        } else {
            card(showsDisclosure: false)
        }
    }

    private func card(showsDisclosure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header(showsDisclosure: showsDisclosure)
            track
            positionTags
            scaleRow
        }
        .padding(14)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    // MARK: - 差距文字

    private func header(showsDisclosure: Bool) -> some View {
        HStack(spacing: 8) {
            if userAhead {
                Text("你领先 \(companionName)")
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(Color.themeLeadGreen)
                Text(Formatters.distance(gap))
                    .font(.themeBody.weight(.bold))
                    .foregroundStyle(Color.themeLeadGreen)
            } else if gap < 50 {
                Text("并驾齐驱")
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(Color.themeAccentText)
            } else {
                Text("\(companionName) 领先你")
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(Color.themeAccentText)
                Text(Formatters.distance(gap))
                    .font(.themeBody.weight(.bold))
                    .foregroundStyle(Color.themeAccentText)
            }

            Spacer(minLength: 0)
            if showsDisclosure {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.gray.opacity(0.5))
            }
        }
    }

    // MARK: - 轨迹

    private var track: some View {
        GeometryReader { geo in
            let usableWidth = max(geo.size.width - trackInset * 2, 1)

            ZStack(alignment: .leading) {
                // 轨道
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.15))
                    .frame(height: 8)

                // 差距高亮段（按窗口刻度计算，与两个标记严格对应）
                let startRatio = min(userRatio, companionRatio)
                let widthRatio = abs(userRatio - companionRatio)
                RoundedRectangle(cornerRadius: 4)
                    .fill(userAhead ? Color.themeLeadGreen.opacity(0.3) : Color.themeAccent.opacity(0.3))
                    .frame(width: CGFloat(widthRatio) * usableWidth, height: 8)
                    .offset(x: trackInset + CGFloat(startRatio) * usableWidth)

                // 伙伴标记：浅橙 + 爪印，与用户标记（深橙 + 人形）在颜色和形状上都可区分，
                // 保证色觉障碍用户也能分辨。
                Circle()
                    .fill(Color.themeCompanionMarker)
                    .frame(width: 16, height: 16)
                    .overlay(Circle().stroke(Color.white, lineWidth: 2))
                    .overlay(
                        Image(systemName: "pawprint.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Color.themePrimaryText.opacity(0.65))
                    )
                    .offset(x: trackInset + CGFloat(companionRatio) * usableWidth - 8)
                    .zIndex(1)

                // 用户标记（领先时更大）
                Circle()
                    .fill(Color.themeAccentText)
                    .frame(width: userMarkerSize, height: userMarkerSize)
                    .overlay(Circle().stroke(Color.white, lineWidth: 2))
                    .overlay(
                        Image(systemName: "person.fill")
                            .font(.system(size: userAhead ? 9 : 8, weight: .bold))
                            .foregroundStyle(.white)
                    )
                    .offset(x: trackInset + CGFloat(userRatio) * usableWidth - userMarkerSize / 2)
                    .zIndex(2)
            }
        }
        .frame(height: 18)
    }

    // MARK: - 两人绝对位置（数值是最可靠的编码，长线路上不能只靠圆点）

    private var positionTags: some View {
        HStack(spacing: 12) {
            personTag(isUser: userDistance <= companionDistance)
            Spacer(minLength: 0)
            personTag(isUser: userDistance > companionDistance)
        }
    }

    private func personTag(isUser: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: isUser ? "person.fill" : "pawprint.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(isUser ? Color.themeAccentText : Color.themeCompanionMarker)
            Text(isUser ? "你" : companionName)
                .font(.themeCaption)
                .foregroundStyle(Color.themeSecondaryText)
            Text(Formatters.distance(isUser ? userDistance : companionDistance))
                .font(.themeCaption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Color.themePrimaryText)
        }
        .lineLimit(1)
    }

    // MARK: - 刻度说明

    private var scaleRow: some View {
        HStack {
            Text(window.isZoomed
                 ? "\(Formatters.distance(window.start)) – \(Formatters.distance(window.end))"
                 : "起点")
            Spacer()
            Text("全程 \(Formatters.distance(routeTotalDistance))")
        }
        .font(.themeCaption)
        .foregroundStyle(Color.gray.opacity(0.6))
    }

    /// 用户标记尺寸：领先时略大，表示"当前主角"。
    private var userMarkerSize: CGFloat {
        userAhead ? 20 : 16
    }

    private var accessibilityText: String {
        let user = "你已走 \(Formatters.distance(userDistance))"
        let companion = "\(companionName)已走 \(Formatters.distance(companionDistance))"
        let zoomNote = window.isZoomed ? "，当前为局部放大显示" : ""
        if gap < 50 {
            return "\(user)，\(companion)，双方并驾齐驱\(zoomNote)"
        }
        return userAhead
            ? "\(user)，\(companion)，你领先 \(Formatters.distance(gap))\(zoomNote)"
            : "\(user)，\(companion)，\(companionName)领先 \(Formatters.distance(gap))\(zoomNote)"
    }
}
