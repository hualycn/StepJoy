//
//  MilestoneBanner.swift
//  StepJoy
//
//  职责：用户达成里程碑时的顶部庆祝横幅（抵达新节点 / 走完整条线路），
//       自动消失，也可点击关闭。
//  依赖：Theme。
//  被谁使用：RootTabView（消费 MainViewModel 的庆祝队列与完成状态）。
//

import SwiftUI

struct MilestoneBanner: View {
    /// 主标题："抵达新节点" / "你走完了整条线路"
    let title: String
    /// 主体：节点名 / 线路名
    let subject: String
    let emoji: String
    /// 更重要的里程碑（走完整条线路）用更明确的触感反馈。
    var isMajor = false
    let onDismiss: () -> Void

    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Text(emoji.isEmpty ? "🎉" : emoji)
                .font(.system(size: 26))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.themeSecondaryText)
                Text(subject)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.themePrimaryText)
            }
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .padding(.horizontal, 16)
        .scaleEffect(appeared ? 1 : 0.92, anchor: .top)
        .opacity(appeared ? 1 : 0)
        .onTapGesture(perform: onDismiss)
        .onAppear {
            if isMajor {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
            AccessibilityNotification.Announcement("\(title) \(subject)").post()
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                    appeared = true
                }
            }
        }
        .task {
            // 自动消失；视图提前移除时 .task 会被取消，不会重复回调。
            try? await Task.sleep(for: Theme.Timing.banner)
            guard !Task.isCancelled else { return }
            onDismiss()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(subject)")
        .accessibilityAddTraits(.isButton)
    }
}

#Preview {
    VStack(spacing: 12) {
        MilestoneBanner(title: "抵达新节点", subject: "樱花亭", emoji: "🌸", onDismiss: {})
        MilestoneBanner(
            title: "你走完了整条线路",
            subject: "徽杭古道",
            emoji: "🏁",
            isMajor: true,
            onDismiss: {}
        )
    }
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.themeBackground)
}
