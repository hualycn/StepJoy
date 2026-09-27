//
//  CompanionAnimationView.swift
//  StepJoy
//
//  职责：伙伴动画视图，用 SwiftUI 原生动画实现（emoji 角色 + 状态动画；无第三方动画库），
//       根据伙伴类型和心情自动切换动画效果。零第三方依赖。
//  依赖：Companion、CompanionMood。
//  被谁使用：CompanionMarker、CompanionTab、CompanionDialogueBubble、OvertakeOverlay。
//
//  动效口径：**轻微、慢速、不抢注意力**——头像常驻在页面里（还会出现在地图标注与对话气泡中），
//  幅度一大就"晃眼"。因此所有循环动画都控制在 5% 缩放 / 1.5° 旋转以内、周期 ≥ 0.9 秒，
//  待机只有极轻微的呼吸（不做透明度闪烁）；只有"被超越/超越"这类一次性时刻才允许稍大的动作。
//  另外统一适配系统「减弱动态效果」：开启后头像完全静止。
//

import SwiftUI

/// 伙伴心情状态。
/// 只有"开心 / 平静"两态：产品上不因用户走得快而让伙伴沮丧（避免负向激励），
/// 因此不再保留不可达的 sad 态。
enum CompanionMood: String {
    case happy
    case neutral

    var emoji: String {
        switch self {
        case .happy: return "😊"
        case .neutral: return "😐"
        }
    }
}

/// 伙伴动画状态。
enum CompanionAnimationState {
    case idle       // 待机：轻微呼吸
    case walk       // 行走：上下弹跳
    case happy      // 开心：旋转+放大
    case shocked    // 震惊：放大+抖动
    case celebrate  // 庆祝：弹跳+旋转

    var loops: Bool {
        switch self {
        case .idle, .walk, .happy: return true
        case .shocked, .celebrate: return false
        }
    }
}

/// 伙伴动画视图（纯 SwiftUI 实现，不依赖 Lottie 等第三方库）。
struct CompanionAnimationView: View {
    let companion: Companion
    var mood: CompanionMood = .neutral
    var animationState: CompanionAnimationState? = nil
    var size: CGFloat = 60

    /// 系统「减弱动态效果」：开启后不做任何循环动画，头像保持静止。
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var animate = false
    /// 待播放动画的任务句柄：换状态时先取消上一条，避免多条循环动画叠加（叠加会越晃越厉害）。
    @State private var animationTask: Task<Void, Never>?

    private var resolvedState: CompanionAnimationState {
        animationState ?? defaultAnimationState(for: mood)
    }

    private func defaultAnimationState(for mood: CompanionMood) -> CompanionAnimationState {
        switch mood {
        case .happy: return .happy
        case .neutral: return .idle
        }
    }

    var body: some View {
        ZStack {
            // 圆形背景
            Circle()
                .fill(backgroundColor.opacity(0.12))
                .frame(width: size, height: size)

            // 角色 emoji + 动画
            Text(companion.type.emoji)
                .font(.system(size: size * 0.55))
                .modifier(AnimationModifier(state: resolvedState, animate: animate, size: size))
        }
        .frame(width: size, height: size)
        .onAppear {
            startAnimation()
        }
        .onChange(of: resolvedState) { _, _ in
            startAnimation()
        }
        .onChange(of: reduceMotion) { _, _ in
            startAnimation()
        }
        .onDisappear {
            animationTask?.cancel()
            animationTask = nil
        }
    }

    private var backgroundColor: Color {
        switch mood {
        case .happy: return .green
        case .neutral: return Color.themeAccent
        }
    }

    private func startAnimation() {
        animationTask?.cancel()
        animationTask = nil

        // 先无动画地回到静止位：否则上一条 repeatForever 动画会继续带着视图摆动，
        // 与新动画叠加后表现为"越晃越大"。
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { animate = false }

        guard !reduceMotion else { return }
        let state = resolvedState
        animationTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            // 循环类状态（待机 / 行走 / 开心）才做无限往返；被超越、超越这类一次性动作只播一遍。
            let curve = animationCurve(for: state)
            withAnimation(state.loops ? curve.repeatForever(autoreverses: true) : curve) {
                animate = true
            }
        }
    }

    private func animationCurve(for state: CompanionAnimationState) -> Animation {
        switch state {
        case .idle:
            return .easeInOut(duration: 3.0)
        case .walk:
            return .easeInOut(duration: 0.9)
        case .happy:
            return .easeInOut(duration: 1.6)
        case .shocked:
            return .interpolatingSpring(stiffness: 220, damping: 16)
        case .celebrate:
            return .spring(response: 0.55, dampingFraction: 0.62)
        }
    }
}

// MARK: - 动画修饰符

private struct AnimationModifier: ViewModifier {
    let state: CompanionAnimationState
    let animate: Bool
    /// 头像尺寸：位移幅度按尺寸取比例，小尺寸（对话气泡 44pt）不会被固定像素幅度晃得过头。
    let size: CGFloat

    func body(content: Content) -> some View {
        switch state {
        case .idle:
            content
                // 极轻的呼吸：只做 ±2% 缩放，不做透明度闪烁。
                .scaleEffect(animate ? 1.02 : 0.98)

        case .walk:
            content
                .offset(y: animate ? -size * 0.03 : size * 0.03)
                .rotationEffect(.degrees(animate ? -1 : 1))

        case .happy:
            content
                .scaleEffect(animate ? 1.05 : 1.0)
                .rotationEffect(.degrees(animate ? 1.5 : -1.5))

        case .shocked:
            content
                .scaleEffect(animate ? 1.08 : 1.0)
                .offset(y: animate ? -size * 0.02 : 0)

        case .celebrate:
            content
                .scaleEffect(animate ? 1.1 : 1.0)
                .rotationEffect(.degrees(animate ? 5 : 0))
                .offset(y: animate ? -size * 0.05 : 0)
        }
    }
}

#Preview("伙伴动效（待机 / 开心）") {
    HStack(spacing: 24) {
        CompanionAnimationView(
            companion: Companion(
                name: "阿步",
                type: .fox,
                personality: .energetic,
                mode: .fixed,
                dailySteps: 6000
            ),
            mood: .neutral,
            size: 84
        )
        CompanionAnimationView(
            companion: Companion(
                name: "团团",
                type: .bear,
                personality: .gentle,
                mode: .fixed,
                dailySteps: 3000
            ),
            mood: .happy,
            size: 84
        )
    }
    .padding()
}
