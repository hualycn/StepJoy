//
//  CompanionDialogueBubble.swift
//  StepJoy
//
//  职责：伙伴对话气泡（头像 + 对话内容 + 小尾巴），用于首页和伙伴页。
//  依赖：CompanionAnimationView、Companion、CompanionMood。
//  被谁使用：HomeTab、CompanionTab。
//

import SwiftUI

struct CompanionDialogueBubble: View {
    let companion: Companion
    let mood: CompanionMood
    let text: String
    /// 点击气泡的回调（如切换对话）
    var onTap: (() -> Void)? = nil
    /// 气泡容器背景：默认白卡；嵌在白色卡片内部时传 themeBackground 以保持层次。
    var backgroundColor: Color = Color.themeCard

    var body: some View {
        // 未提供点击回调时按纯展示渲染，避免出现无反馈的可点区域。
        if let onTap {
            Button(action: onTap) {
                bubbleContent
            }
            .buttonStyle(.plain)
            .accessibilityHint("轻点换一句")
        } else {
            bubbleContent
        }
    }

    private var bubbleContent: some View {
        HStack(alignment: .top, spacing: 10) {
                // 伙伴头像
                CompanionAnimationView(companion: companion, mood: mood, size: 44)
                    .background(
                        Circle()
                            .fill(Color.themeCard)
                            .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
                    )

                // 对话气泡
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(companion.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.themeAccent.opacity(0.8))
                        // 可点击时才出现的小提示：不加这枚图标，用户不会知道气泡能点。
                        if onTap != nil {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.themeAccent.opacity(0.55))
                                .accessibilityHidden(true)
                        }
                        Spacer(minLength: 0)
                    }
                    Text(text)
                        .font(.system(size: 15))
                        .foregroundStyle(Color.primary.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.themeAccent.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
                .overlay(
                    // 小尾巴
                    Triangle()
                        .fill(Color.themeAccent.opacity(0.08))
                        .frame(width: 10, height: 10)
                        .offset(x: -5, y: 8),
                    alignment: .topLeading
                )

                Spacer(minLength: 0)
        }
        .padding(12)
        .background(backgroundColor)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }
}

/// 气泡小尾巴三角形。
private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
