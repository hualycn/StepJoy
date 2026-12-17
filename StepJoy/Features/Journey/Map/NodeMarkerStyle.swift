//
//  NodeMarkerStyle.swift
//  StepJoy
//
//  职责：地图节点/虚拟位置标记的统一视觉。
//       节点 = emoji 圆徽 + 状态环（已完成/当前/未到达）+ 起点旗/终点旗 + 当前光晕呼吸与指针；
//       虚拟位置 = 双层脉冲环 + 方向三角。
//  依赖：Theme、NodeDisplayItem。
//  被谁使用：MapRouteCard、RouteMapFullScreenView。
//

import SwiftUI

/// 标记尺寸档位：regular = 全屏地图，compact = 主屏卡片。
enum RouteMarkerSize {
    case regular
    case compact
}

// MARK: - 节点标记

struct RouteNodeMarker: View {
    let node: NodeDisplayItem
    let isStart: Bool
    let isEnd: Bool
    var isSelected = false
    var isAnimated = true
    var size: RouteMarkerSize = .regular

    private var base: CGFloat { size == .regular ? 32 : 25 }
    private var emojiFont: CGFloat { size == .regular ? 16 : 12.5 }
    private var haloRadius: CGFloat { size == .regular ? 26 : 19 }
    private var pointerWidth: CGFloat { size == .regular ? 14 : 11 }

    private var ringWidth: CGFloat {
        switch node.status {
        case .completed: return size == .regular ? 3 : 2.5
        case .current: return size == .regular ? 3.5 : 3
        case .upcoming: return size == .regular ? 2 : 1.8
        case .finish: return size == .regular ? 3 : 2.5
        }
    }

    private var ringColor: Color {
        if isStart { return Color.themeAccent }
        if isEnd { return Color.themePrimaryText }
        switch node.status {
        case .completed, .current: return Color.themeAccent
        case .upcoming: return Color.themeSecondaryText.opacity(0.55)
        case .finish: return Color.themePrimaryText
        }
    }

    private var isCurrent: Bool { node.status == .current }

    var body: some View {
        ZStack {
            if isCurrent {
                if isAnimated {
                    halo(animated: true)
                } else {
                    halo(animated: false)
                }
                pointer
            }
            badge
        }
        .scaleEffect(isSelected ? 1.16 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isSelected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private var badge: some View {
        ZStack {
            Circle()
                .fill(.white)
            Circle()
                .stroke(ringColor, lineWidth: ringWidth)
            Text(displayEmoji)
                .font(.system(size: emojiFont))
        }
        .frame(width: base, height: base)
    }

    /// 当前目标：呼吸光晕（动画）或静态浅晕（动画关闭/减少动效）。
    private func halo(animated: Bool) -> some View {
        Group {
            if animated {
                HaloRing(color: ringColor, radius: haloRadius)
            } else {
                Circle()
                    .fill(ringColor.opacity(0.2))
                    .frame(width: haloRadius * 2, height: haloRadius * 2)
            }
        }
    }

    /// 气泡指针：当前目标徽标下方的白色小三角，尖端指向坐标点。
    private var pointer: some View {
        TriangleShape()
            .fill(.white)
            .overlay(TriangleShape().stroke(ringColor, lineWidth: 1.5))
            .frame(width: pointerWidth, height: pointerWidth * 0.62)
            .offset(y: base / 2 + pointerWidth * 0.18)
    }

    private var displayEmoji: String {
        if isStart { return "🚩" }
        if isEnd { return "🏁" }
        return node.emoji.isEmpty ? "·" : node.emoji
    }

    private var label: String {
        let statusText: String
        if isStart {
            statusText = "起点"
        } else if isEnd {
            statusText = "终点"
        } else {
            switch node.status {
            case .completed: statusText = "已到达"
            case .current: statusText = "下一目标"
            case .upcoming: statusText = "未到达"
            case .finish: statusText = "终点"
            }
        }
        return "\(statusText) \(node.name)"
    }
}

// MARK: - 虚拟位置标记

struct VirtualPositionMarker: View {
    /// 行进方向（度，正北为 0、顺时针），nil 时不显示方向三角。
    var heading: Double?
    var isAnimated = true
    var compact = false

    private var core: CGFloat { compact ? 11 : 14 }

    var body: some View {
        ZStack {
            if isAnimated {
                PulseRing(color: Color.themeAccent, core: core, delay: 0)
                PulseRing(color: Color.themeAccent, core: core, delay: 0.55)
            } else {
                Circle()
                    .fill(Color.themeAccent.opacity(0.16))
                    .frame(width: core * 2.8, height: core * 2.8)
            }

            Circle()
                .fill(Color.themeAccent)
                .frame(width: core, height: core)
                .overlay(Circle().stroke(.white, lineWidth: compact ? 1.8 : 2.2))

            if let heading {
                Image(systemName: "triangle.fill")
                    .font(.system(size: compact ? 5.5 : 7, weight: .bold))
                    .foregroundStyle(Color.themeAccent)
                    .offset(x: core * 0.78)
                    .rotationEffect(.degrees(heading - 90))
                    .shadow(color: .white.opacity(0.85), radius: 1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("当前位置")
    }
}

// MARK: - 内部形状与动画

/// 呼吸光晕：透明度 + 缩放往复。
private struct HaloRing: View {
    let color: Color
    let radius: CGFloat
    @State private var pulsing = false

    var body: some View {
        Circle()
            .fill(color.opacity(pulsing ? 0.05 : 0.24))
            .frame(width: radius * 2, height: radius * 2)
            .scaleEffect(pulsing ? 1.22 : 1)
            .onAppear {
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                    pulsing = true
                }
            }
    }
}

/// 脉冲扩散环：从核心向外扩散并淡出（可多环交错）。
private struct PulseRing: View {
    let color: Color
    let core: CGFloat
    let delay: Double
    @State private var pulse = false

    var body: some View {
        Circle()
            .stroke(color.opacity(pulse ? 0 : 0.5), lineWidth: 1.6)
            .frame(width: core * 2.2, height: core * 2.2)
            .scaleEffect(pulse ? 1.9 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false).delay(delay)) {
                    pulse = true
                }
            }
    }
}

/// 等边三角（指针用，尖端向下）。
private struct TriangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
