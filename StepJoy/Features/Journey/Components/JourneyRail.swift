//
//  JourneyRail.swift
//  StepJoy
//
//  职责：首页旅程卡里的路径条——把"起点节点 → 下一站节点"这一段路画成一条虚线路径，
//       用户与伙伴各占一个标记，两端用节点 emoji 当路牌，下方标注起终点与实际里程。
//  关键设计：
//   · 刻度窗口固定为当前路段 [起点里程, 下一站里程]，而不是整条线路：20 km 线路上 559 m 的差距
//     用整条线路做刻度只会压成一个点，用"我这一段路"做刻度才能回答"我在哪、离下一站多远"。
//   · 走过的部分画实线、前方画虚线，所以进度为 0 时也读得出"路在前面"。
//   · 两人在屏幕上靠得比一个标记还近时，只把伙伴标记做最小间距排布（不改变谁在前），
//     精确差距由上方"领先 xxx"文字给出，避免两个圆点重叠成一个。
//   · 伙伴已越过下一站时标记停在路牌位置，读作"已经到站"。
//  依赖：Theme、Formatters、NodeDisplayItem / SegmentDisplayItem。
//  被谁使用：HomeTab。
//

import SwiftUI

struct JourneyRail: View {
    let segment: SegmentDisplayItem
    let userDistance: Double
    /// 伙伴位置；未启用伙伴时为 nil（只画用户标记）
    let companion: (name: String, distance: Double)?

    /// 两端路牌与轨迹的左右留白，保证标记不会被裁掉
    private let inset: CGFloat = 16
    /// 轨迹所在的纵向位置（路牌在上、轨迹在下）
    private let railY: CGFloat = 26
    private let markerSize: CGFloat = 18
    /// 两个标记的最小水平间距（像素）
    private let minSeparation: CGFloat = 22

    private var startDistance: Double { segment.from.distanceFromStart }
    /// 段长为零的线路数据（首尾同址的环线）会让除数为 0，这里兜一个 1 m 的下限。
    private var endDistance: Double { max(segment.to.distanceFromStart, startDistance + 1) }

    private func ratio(_ distance: Double) -> Double {
        min(max((distance - startDistance) / (endDistance - startDistance), 0), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            trackArea
            captions
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    // MARK: - 路径与标记

    private var trackArea: some View {
        GeometryReader { geo in
            let usable = max(geo.size.width - inset * 2, 1)
            let userX = inset + CGFloat(ratio(userDistance)) * usable
            let companionX = separatedCompanionX(
                companion.map { inset + CGFloat(ratio($0.distance)) * usable },
                from: userX,
                usable: usable
            )

            ZStack(alignment: .topLeading) {
                // 前方的路：整段虚线
                RailLine(startRatio: 0, endRatio: 1, inset: inset, railY: railY)
                    .stroke(
                        Color.themeAccent.opacity(0.5),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [5, 6])
                    )

                // 走过的路：实线覆盖在虚线上
                RailLine(startRatio: 0, endRatio: CGFloat(ratio(userDistance)), inset: inset, railY: railY)
                    .stroke(
                        Color.themeAccent,
                        style: StrokeStyle(lineWidth: 3, lineCap: .round)
                    )

                endFlag(segment.from.emoji, x: inset)
                endFlag(segment.to.emoji, x: inset + usable)

                // companionX 只有在启用伙伴时才有值（separatedCompanionX 对 nil 返回 nil）。
                if let companionX {
                    marker(
                        symbol: "pawprint.fill",
                        fill: Color.themeCompanionMarker,
                        iconColor: Color.themePrimaryText.opacity(0.7),
                        size: markerSize - 2,
                        x: companionX
                    )
                }

                marker(
                    symbol: "person.fill",
                    // 同上：白色图标需要够深的底色。
                    fill: Color.themeAccentFill,
                    iconColor: .white,
                    size: markerSize,
                    x: userX
                )
            }
        }
        .frame(height: 38)
    }

    private func endFlag(_ emoji: String, x: CGFloat) -> some View {
        Text(emoji)
            .font(.system(size: 15))
            .frame(width: 22, height: 18)
            .offset(x: x - 11, y: 0)
            .accessibilityHidden(true)
    }

    private func marker(symbol: String, fill: Color, iconColor: Color, size: CGFloat, x: CGFloat) -> some View {
        Circle()
            .fill(fill)
            .frame(width: size, height: size)
            .overlay(Circle().stroke(Color.themeCard, lineWidth: 2))
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: size * 0.45, weight: .bold))
                    .foregroundStyle(iconColor)
            )
            .offset(x: x - size / 2, y: railY - size / 2)
    }

    /// 伙伴标记的最小可视间距：只挪像素，不改变"谁在前"。
    private func separatedCompanionX(_ raw: CGFloat?, from userX: CGFloat, usable: CGFloat) -> CGFloat? {
        guard let raw else { return nil }
        guard abs(raw - userX) < minSeparation else { return raw }
        let isAhead = raw >= userX
        let candidate = userX + (isAhead ? minSeparation : -minSeparation)
        return min(max(candidate, inset), inset + usable)
    }

    // MARK: - 起终点标注

    private var captions: some View {
        let start = Text(startCaption).foregroundStyle(Color.themeSecondaryText)
        let end = Text(endCaption).foregroundStyle(Color.themeSecondaryText)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                start
                Spacer(minLength: 8)
                end
                remainingCaption
            }
            VStack(alignment: .leading, spacing: 3) {
                start
                end
                remainingCaption
            }
        }
        .font(.themeCaption)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var remainingCaption: some View {
        if !segment.isFinished {
            Text(Formatters.distance(segment.remaining))
                .foregroundStyle(Color.themeTertiaryText)
                .monospacedDigit()
        }
    }

    private var startCaption: String {
        "\(segment.from.status == .completed ? "已过" : "起点") · \(segment.from.name)"
    }

    private var endCaption: String {
        "\(segment.isFinished ? "终点" : "下一站") · \(segment.to.name)"
    }

    private var accessibilityText: String {
        var text = "当前路段 \(segment.from.name) 到 \(segment.to.name)。"
        text += "你已走 \(Formatters.distance(userDistance))"
        if let companion {
            text += "，\(companion.name)已走 \(Formatters.distance(companion.distance))"
        }
        if !segment.isFinished {
            text += "，距 \(segment.to.name) 还有 \(Formatters.distance(segment.remaining))"
        }
        return text + "。"
    }
}

/// 路径条上的一段线（按窗口比例定位，保证与标记位置严格对应）。
private struct RailLine: Shape {
    var startRatio: CGFloat
    var endRatio: CGFloat
    var inset: CGFloat
    var railY: CGFloat

    func path(in rect: CGRect) -> Path {
        let usable = max(rect.width - inset * 2, 1)
        var path = Path()
        path.move(to: CGPoint(x: inset + startRatio * usable, y: railY))
        path.addLine(to: CGPoint(x: inset + endRatio * usable, y: railY))
        return path
    }
}
