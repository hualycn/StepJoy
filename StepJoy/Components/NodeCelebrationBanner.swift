//
//  NodeCelebrationBanner.swift
//  StepJoy
//
//  职责：用户跨过线路节点时的庆祝提示（顶部横幅，自动消失，也可点击关闭）。
//  依赖：Theme。
//  被谁使用：RootTabView（消费 MainViewModel.celebratedNode）。
//

import SwiftUI

struct NodeCelebrationBanner: View {
    let nodeName: String
    let nodeEmoji: String
    let onDismiss: () -> Void

    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Text(nodeEmoji.isEmpty ? "🎉" : nodeEmoji)
                .font(.system(size: 26))
            VStack(alignment: .leading, spacing: 2) {
                Text("抵达新节点")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.themeSecondaryText)
                Text(nodeName)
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
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            AccessibilityNotification.Announcement("抵达新节点 \(nodeName)").post()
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
            // 停留 3.5 秒，点击可立即关闭，减少"没看到就消失"的挫败。
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            onDismiss()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("抵达新节点 \(nodeName)")
        .accessibilityAddTraits(.isButton)
    }
}

#Preview {
    NodeCelebrationBanner(nodeName: "樱花亭", nodeEmoji: "🌸", onDismiss: {})
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.themeBackground)
}
