//
//  SegmentViews.swift
//  StepJoy
//
//  职责：「当前路段」的共享视图——两端节点方框 + 段内进度条（含已走/百分比/剩余标注）。
//       首页与线路页都要展示同一段路，之前两处各写一份实现，容易随时间走样。
//  依赖：Theme、Formatters、SegmentDisplayItem。
//  被谁使用：HomeTab（首页当前路段卡）、RouteTab（线路页当前路段卡）。
//

import SwiftUI

/// 两端节点方框：左 = 上一个已到达节点，右 = 下一个目标节点。
struct SegmentEndpoints: View {
    let segment: SegmentDisplayItem

    var body: some View {
        HStack(spacing: 8) {
            endpointBox(
                node: segment.from,
                caption: segment.from.status == .completed ? "已到达" : "起点"
            )

            Image(systemName: "arrow.right")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.themeAccentText)
                .accessibilityHidden(true)

            endpointBox(
                node: segment.to,
                caption: segment.isFinished ? "已到达" : "目标"
            )
        }
    }

    private func endpointBox(node: NodeDisplayItem, caption: String) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                if !node.emoji.isEmpty {
                    Text(node.emoji).font(.system(size: 15))
                }
                Text(node.name)
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(Color.themePrimaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text("\(caption) · \(Formatters.kilometersRounded(node.distanceFromStart)) km")
                .font(.themeCaption)
                .foregroundStyle(Color.themeSecondaryText)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.small)
                .fill(Color.themeBackground)
        )
        .accessibilityElement(children: .combine)
    }
}

/// 段内进度条 + 三段式标注（已走 / 百分比 / 剩余）。
struct SegmentProgress: View {
    let segment: SegmentDisplayItem

    var body: some View {
        VStack(spacing: 6) {
            ProgressTrack(progress: segment.percent / 100, height: 8)

            HStack {
                Text("已走 \(Formatters.distance(segment.covered))")
                Spacer()
                Text("剩余 \(Formatters.distance(segment.remaining))")
            }
            .overlay {
                Text("\(Int(segment.percent))%")
            }
            .font(.themeCaption)
            .foregroundStyle(Color.themeSecondaryText)
            .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "本段已走 \(Formatters.distance(segment.covered))，完成 \(Int(segment.percent))%，剩余 \(Formatters.distance(segment.remaining))"
        )
    }
}
