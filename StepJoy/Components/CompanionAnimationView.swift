//
//  CompanionAnimationView.swift
//  StepJoy
//
//  职责：伙伴动画视图，用 SwiftUI 原生动画实现（emoji 角色 + 状态动画；无第三方动画库），
//       根据伙伴类型和心情自动切换动画效果。零第三方依赖。
//  依赖：Companion、CompanionMood。
//  被谁使用：CompanionMarker、CompanionTab、CompanionDialogueBubble、OvertakeOverlay。
//

import SwiftUI

/// 伙伴心情状态。
enum CompanionMood: String {
    case happy
    case neutral
    case sad

    var title: String {
        switch self {
        case .happy: return "开心"
        case .neutral: return "平静"
        case .sad: return "沮丧"
        }
    }

    var emoji: String {
        switch self {
        case .happy: return "😊"
        case .neutral: return "😐"
        case .sad: return "😢"
        }
    }
}

/// 伙伴动画状态。
enum CompanionAnimationState {
    case idle       // 待机：轻微呼吸
    case walk       // 行走：上下弹跳
    case happy      // 开心：旋转+放大
    case sad        // 沮丧：下垂+摇头
    case shocked    // 震惊：放大+抖动
    case celebrate  // 庆祝：弹跳+旋转

    var loops: Bool {
        switch self {
        case .idle, .walk, .happy, .sad: return true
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

    @State private var animate = false

    private var resolvedState: CompanionAnimationState {
        animationState ?? defaultAnimationState(for: mood)
    }

    private func defaultAnimationState(for mood: CompanionMood) -> CompanionAnimationState {
        switch mood {
        case .happy: return .happy
        case .neutral: return .idle
        case .sad: return .sad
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
                .modifier(AnimationModifier(state: resolvedState, animate: animate))
        }
        .frame(width: size, height: size)
        .onAppear {
            startAnimation()
        }
        .onChange(of: resolvedState) { _, _ in
            startAnimation()
        }
    }

    private var backgroundColor: Color {
        switch mood {
        case .happy: return .green
        case .neutral: return Color.themeAccent
        case .sad: return .blue
        }
    }

    private func startAnimation() {
        animate = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            withAnimation(resolvedState.loops ? animationCurve.repeatForever(autoreverses: true) : animationCurve) {
                animate = true
            }
        }
    }

    private var animationCurve: Animation {
        switch resolvedState {
        case .idle:
            return .easeInOut(duration: 2.0)
        case .walk:
            return .easeInOut(duration: 0.4)
        case .happy:
            return .spring(response: 0.4, dampingFraction: 0.5)
        case .sad:
            return .easeInOut(duration: 1.5)
        case .shocked:
            return .interpolatingSpring(stiffness: 300, damping: 8)
        case .celebrate:
            return .spring(response: 0.3, dampingFraction: 0.4)
        }
    }
}

// MARK: - 动画修饰符

private struct AnimationModifier: ViewModifier {
    let state: CompanionAnimationState
    let animate: Bool

    func body(content: Content) -> some View {
        switch state {
        case .idle:
            content
                .scaleEffect(animate ? 1.05 : 0.95)
                .opacity(animate ? 1.0 : 0.85)

        case .walk:
            content
                .offset(y: animate ? -4 : 2)
                .rotationEffect(.degrees(animate ? -3 : 3))

        case .happy:
            content
                .scaleEffect(animate ? 1.2 : 0.9)
                .rotationEffect(.degrees(animate ? 10 : -10))

        case .sad:
            content
                .offset(y: animate ? 4 : 0)
                .rotationEffect(.degrees(animate ? -5 : 5))
                .opacity(animate ? 0.7 : 1.0)

        case .shocked:
            content
                .scaleEffect(animate ? 1.35 : 1.0)
                .offset(y: animate ? -3 : 2)

        case .celebrate:
            content
                .scaleEffect(animate ? 1.3 : 0.8)
                .rotationEffect(.degrees(animate ? 360 : 0))
                .offset(y: animate ? -8 : 0)
        }
    }
}
