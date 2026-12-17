//
//  CompanionMarker.swift
//  StepJoy
//
//  职责：地图上的伙伴标记（角色动画 + 名字标签 + 与用户的相对位置状态）。
//  依赖：CompanionAnimationView、Companion、CompanionMood。
//  被谁使用：MapRouteCard（Map Annotation）。
//
//  说明：头顶胶囊 = 伙伴 emoji + 伙伴名字 + 状态徽标（"领先你"/"追赶中"）。
//       地图标注会被 MapKit 压缩宽度，文字一旦被挤压就会截断成"…"（看起来像三个点），
//       因此这里整块内容用 fixedSize 固定为理想尺寸，文字不会再被截断。
//

import SwiftUI
import MapKit

/// 地图伙伴标记（用于 Map Annotation）。
struct CompanionMarker: View {
    let companion: Companion
    let mood: CompanionMood
    let isAhead: Bool
    var size: CGFloat = 42

    var body: some View {
        VStack(spacing: 4) {
            nameLabel

            // Lottie 动画
            CompanionAnimationView(companion: companion, mood: mood, size: size)
                .background(
                    Circle()
                        .fill(Color.white)
                        .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                )
                .overlay(
                    // 与首页对比卡的语义一致：伙伴领先你 = 橙色（提醒），伙伴落后 = 绿色（你领先）
                    Circle()
                        .stroke(isAhead ? Color.themeAccent : Color.themeLeadGreen, lineWidth: 2)
                )
        }
        // 关键：固定为理想尺寸，避免地图标注压缩内容把状态文字截断成"…"。
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("伙伴 \(companion.name)，\(statusText)")
    }

    /// 头顶标签：emoji + 名字 + 状态徽标。
    private var nameLabel: some View {
        HStack(spacing: 4) {
            Text(companion.type.emoji)
                .font(.system(size: 12))
            Text(companion.name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)

            // 状态徽标：颜色只做信息载体、底色保持中性，深浅色模式下对比度都稳定。
            HStack(spacing: 3) {
                Circle()
                    .fill(isAhead ? Color.themeAccent : Color.themeLeadGreen)
                    .frame(width: 6, height: 6)
                Text(statusBadgeText)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Color.white.opacity(0.18))
            .clipShape(Capsule())
            .fixedSize()
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.6))
        .clipShape(Capsule())
    }

    /// 以"用户"为主语的表述，避免"领先/落后"到底指谁的歧义。
    private var statusBadgeText: String {
        isAhead ? "领先你" : "追赶中"
    }

    private var statusText: String {
        isAhead ? "领先你" : "正在追赶你"
    }
}
