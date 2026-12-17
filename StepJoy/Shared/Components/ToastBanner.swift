//
//  ToastBanner.swift
//  StepJoy
//
//  职责：轻量一次性提示（底部胶囊卡片），3.5 秒自动消失、点击可立即关闭。
//       用于"切换线路后伙伴从起点重新出发"这类需要一句解释、但不值得打断流程的说明。
//       放在底部是为了不与顶部的节点庆祝横幅抢位置。
//  依赖：Theme。
//  被谁使用：RootTabView。
//

import SwiftUI

struct ToastBanner: View {
    let icon: String
    let text: String
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.themeAccentText)
            Text(text)
                .font(.themeFootnote)
                .foregroundStyle(Color.themePrimaryText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .scaleEffect(appeared ? 1 : 0.96, anchor: .bottom)
        .opacity(appeared ? 1 : 0)
        .onTapGesture(perform: onDismiss)
        .task {
            // 自动消失；视图提前移除时 .task 会被取消，不会重复回调。
            try? await Task.sleep(for: Theme.Timing.banner)
            guard !Task.isCancelled else { return }
            onDismiss()
        }
        .onAppear {
            AccessibilityNotification.Announcement(text).post()
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    appeared = true
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isButton)
    }
}

#Preview {
    ToastBanner(
        icon: "pawprint.fill",
        text: "伙伴在「318川藏线」从起点重新出发",
        onDismiss: {}
    )
    .frame(maxHeight: .infinity, alignment: .bottom)
    .background(Color.themeBackground)
}
