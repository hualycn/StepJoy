//
//  ProgressRing.swift
//  StepJoy
//
//  职责：圆环进度图形——底环 + 渐变进度弧（圆头收尾），中心内容由调用方叠加。
//       首页主卡用它画"内外双环"（外环用户、内环伙伴），让完成度有一个明确的视觉落点。
//  依赖：Theme（主色 / 轨道色）。
//  被谁使用：HomeTab。
//

import SwiftUI

struct ProgressRing: View {
    /// 进度 0~1（越界会收敛，避免画出超过一圈的弧）
    let progress: Double
    /// 进度弧的渐变色（首尾同色可让整圈收口更自然）
    var colors: [Color] = [Color.themeAccent, Color.themeAccentText, Color.themeAccent]
    var size: CGFloat = 92
    var lineWidth: CGFloat = 9

    private var clampedProgress: Double {
        min(max(progress, 0), 1)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.themeTrack, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

            Circle()
                .trim(from: 0, to: clampedProgress)
                .stroke(
                    AngularGradient(
                        colors: colors,
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                // 从 12 点方向起画，符合"进度从零开始顺时针长出来"的直觉。
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
        .animation(.easeOut(duration: 0.6), value: clampedProgress)
        .accessibilityHidden(true)
    }
}
