//
//  ProgressTrack.swift
//  StepJoy
//
//  职责：统一的进度轨道组件（胶囊底槽 + 进度填充）。
//       此前首页目标条、线路页段内条、线路列表条、我的旅程条、伙伴位置轨道、差距卡轨道
//       各自手写一遍 GeometryReader + 两个 Capsule，颜色/圆角/最小可见宽度各写各的。
//  依赖：Theme。
//  被谁使用：HomeTab、RouteTab（含 RouteListSheet）、JourneySummaryView、CompanionPositionSheet、
//           CompanionTab、GapIndicator。
//

import SwiftUI

struct ProgressTrack: View {
    /// 进度 0~1（越界会收敛）。
    let progress: Double
    var height: CGFloat = 8
    var fill: Color = Color.themeAccent
    var track: Color = Color.themeTrack
    /// 进度大于 0 时至少渲染的宽度：避免"走了却看着像没走"。
    var minimumFillWidth: CGFloat = 0

    private var clampedProgress: Double {
        min(max(progress, 0), 1)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                if clampedProgress > 0 {
                    Capsule()
                        .fill(fill)
                        .frame(width: max(geo.size.width * clampedProgress, minimumFillWidth))
                }
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.5), value: clampedProgress)
        .accessibilityHidden(true)
    }
}
