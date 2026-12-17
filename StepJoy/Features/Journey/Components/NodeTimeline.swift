//
//  NodeTimeline.swift
//  StepJoy
//
//  职责：纵向时间线展示线路所有节点及其状态与描述。
//       扁平、无卡片背景：左侧圆点 + 贯穿竖线，右侧节点名与里程。
//       节点状态统一用主色表达：
//         已到达 = 主色实心圆点；进行中 = 主色描边圆点 + 主色光晕；未到达 = 灰色圆点。
//       仅"进行中"节点显示描述，避免信息重复。
//  依赖：Theme、Formatters、NodeStatus、NodeDisplayItem。
//  被谁使用：RouteTab（原 MainScreen）。
//

import SwiftUI

struct NodeTimeline: View {
    let nodes: [NodeDisplayItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 身份用序列位置（offset）而非节点 id：环线首尾为同一节点实体时 id 会重复，
            // 若以 id 作为 ForEach 身份会导致渲染异常；.id(index) 同时保证 scrollTo 定位唯一。
            ForEach(Array(nodes.enumerated()), id: \.offset) { index, node in
                NodeRow(item: node, isLast: index == nodes.count - 1)
                    .id(index)
            }
        }
    }
}

private struct NodeRow: View {
    let item: NodeDisplayItem
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // 左列：圆点 + 下方贯穿竖线
            VStack(spacing: 0) {
                dot
                if !isLast {
                    Color.themeTrack
                        .frame(width: 2)
                        .frame(minHeight: 16)
                }
            }

            // 右列：名称 + 里程；仅进行中节点显示描述
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.name)
                        .font(.system(size: 16, weight: item.status == .current ? .bold : .regular))
                        .foregroundStyle(nameColor)
                    Spacer(minLength: 8)
                    Text("\(Formatters.kilometersRounded(item.distanceFromStart)) km")
                        .font(.system(size: 14, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(Color.themeSecondaryText)
                }

                if item.status == .current, !item.nodeDescription.isEmpty {
                    Text(item.nodeDescription)
                        .font(.system(size: 15))
                        .foregroundStyle(Color.themePrimaryText.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }
            .padding(.bottom, isLast ? 0 : 18)
        }
    }

    // MARK: - 圆点

    private var dot: some View {
        ZStack {
            if item.status == .current {
                // 进行中：主色光晕
                Circle()
                    .fill(Color.themeAccent.opacity(0.16))
                    .frame(width: 22, height: 22)
            }
            Circle()
                .fill(dotFill)
                .frame(width: 12, height: 12)
                .overlay(
                    Circle()
                        .stroke(item.status == .current ? Color.themeAccent : .clear, lineWidth: 2)
                )
        }
        .frame(width: 22, height: 22)
    }

    private var dotFill: Color {
        switch item.status {
        case .completed: Color.themeAccent
        case .current: Color.themeCard
        case .upcoming, .finish: Color.themeTrack
        }
    }

    private var nameColor: Color {
        switch item.status {
        case .current: Color.themeAccent
        case .completed, .finish: Color.themeSecondaryText
        case .upcoming: Color.themePrimaryText.opacity(0.7)
        }
    }
}
