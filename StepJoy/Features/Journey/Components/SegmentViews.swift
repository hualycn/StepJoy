//
//  SegmentViews.swift
//  StepJoy
//
//  职责：「当前路段」的共享视图——两端节点方框 + 段内进度条（含已走/百分比/剩余标注）。
//  依赖：Theme、Formatters、SegmentDisplayItem。
//  被谁使用：RouteTab（线路页当前路段卡）。
//

import SwiftUI

/// 先展示上一个已到达节点，再展示目标节点。窄栏和大字号时上下排列。
struct SegmentEndpoints: View {
    let segment: SegmentDisplayItem
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.pageMetrics) private var metrics

    var body: some View {
        let stack = typeSize >= .xxLarge || metrics.contentWidth < 330
        let layout = stack ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            endpointBox(
                node: segment.from,
                caption: segment.from.status == .completed ? "已到达" : "起点"
            )

            Image(systemName: stack ? "arrow.down" : "arrow.right")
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
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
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
        let covered = Text("已走 \(Formatters.distance(segment.covered))")
        let percent = Text("\(Int(segment.percent))%")
        let remaining = Text("剩余 \(Formatters.distance(segment.remaining))")
        VStack(spacing: 6) {
            ProgressTrack(progress: segment.percent / 100, height: 8)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    covered
                    Spacer(minLength: 0)
                    percent
                    Spacer(minLength: 0)
                    remaining
                }
                VStack(alignment: .leading, spacing: 4) {
                    covered
                    percent
                    remaining
                }
                .frame(maxWidth: .infinity, alignment: .leading)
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
