//
//  ProgressRing.swift
//  StepJoy
//
//  职责：展示整体完成进度的环形图（扁平、单色主色）。
//  依赖：Theme、Formatters。
//  被谁使用：MainScreen。
//

import SwiftUI

struct ProgressRing: View {
    let overallPercent: Double
    let completedMeters: Double
    let totalMeters: Double

    private let ringSize: CGFloat = 160
    private let lineWidth: CGFloat = 12

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(Theme.Colors.track, lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: max(0, min(overallPercent, 100)) / 100)
                    .stroke(Theme.Colors.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.8), value: overallPercent)
                VStack(spacing: 2) {
                    Text("\(Formatters.percent(overallPercent))%")
                        .font(.system(size: 38, weight: .bold))
                        .foregroundStyle(Theme.Colors.ink)
                        .monospacedDigit()
                    Text("线路完成")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.inkSoft)
                }
            }
            .frame(width: ringSize, height: ringSize)

            Text("已完成 \(Formatters.kilometers(completedMeters)) / \(Formatters.kilometersRounded(totalMeters)) km")
                .font(.footnote)
                .foregroundStyle(Theme.Colors.inkSoft)
        }
    }
}
