//
//  OvertakeOverlay.swift
//  StepJoy
//
//  职责：超越事件全屏特效（用户超越伙伴 / 伙伴超越用户），自动消失。
//  依赖：CompanionAnimationView、Companion。
//  被谁使用：RootTabView（全局覆盖层）。
//

import SwiftUI

struct OvertakeOverlay: View {
    let companion: Companion
    let type: OvertakeType
    let onDismiss: () -> Void

    @State private var scale: CGFloat = 0.5
    @State private var opacity: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 超越事件的播报文案（VoiceOver 与视觉文案共用）。
    private var message: String {
        type == .userOvertakes ? "你超越了 \(companion.name)！" : "\(companion.name) 超过了你！"
    }

    var body: some View {
        ZStack {
            // 半透明背景
            Color.black.opacity(0.4)
                .ignoresSafeArea()

            // 特效内容
            VStack(spacing: 16) {
                CompanionAnimationView(
                    companion: companion,
                    animationState: type == .userOvertakes ? .shocked : .celebrate,
                    size: 100
                )

                Text(type.title)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)

                Text(message)
                    .font(.system(size: 17))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(32)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .fill(type == .userOvertakes ? Color.green.opacity(0.9) : Color.themeAccent.opacity(0.9))
            )
            .scaleEffect(scale)
            .opacity(opacity)
        }
        // 让遮罩层成为无障碍焦点，避免 VoiceOver 读到下层内容。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(type.title)。\(message)")
        .accessibilityAddTraits(.isModal)
        .onAppear {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            AccessibilityNotification.Announcement("\(type.title)。\(message)").post()
            if reduceMotion {
                scale = 1.0
                opacity = 1.0
            } else {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
                    scale = 1.0
                    opacity = 1.0
                }
            }
        }
        .task {
            // 停留时间比原先略长，保证用户能读完；点击可立即关闭。
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            dismissWithAnimation()
        }
        .onTapGesture {
            dismissWithAnimation()
        }
    }

    private func dismissWithAnimation() {
        if reduceMotion {
            onDismiss()
            return
        }
        withAnimation(.easeOut(duration: 0.3)) {
            scale = 0.8
            opacity = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            onDismiss()
        }
    }
}
