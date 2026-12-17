//
//  TodayStepsWidget.swift
//  StepJoyWidget（组件扩展 target）
//
//  职责：「今日步数」组件定义（小 / 中 / 锁屏圆 / 锁屏矩形 / 锁屏行内）。
//  依赖：WidgetKit、StepJoyTimelineProvider、TodayStepsViews。
//  被谁使用：StepJoyWidgetBundle。
//

import SwiftUI
import WidgetKit

struct TodayStepsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: StepJoyWidgetKind.todaySteps,
            provider: StepJoyTimelineProvider(kind: StepJoyWidgetKind.todaySteps)
        ) { entry in
            TodayStepsWidgetView(entry: entry)
        }
        .configurationDisplayName("今日步数")
        .description("今天走了多少、离目标还差多少，一眼看到。")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline,
        ])
    }
}

struct TodayStepsWidgetView: View {
    let entry: StepJoyTimelineEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                switch family {
                case .accessoryCircular:
                    TodayStepsAccessoryCircularView(snapshot: snapshot, context: entry.context, now: entry.date)
                case .accessoryRectangular:
                    TodayStepsAccessoryRectangularView(snapshot: snapshot, context: entry.context, now: entry.date)
                case .accessoryInline:
                    TodayStepsAccessoryInlineView(snapshot: snapshot, context: entry.context, now: entry.date)
                case .systemSmall:
                    TodayStepsSmallView(snapshot: snapshot, context: entry.context, now: entry.date)
                default:
                    TodayStepsMediumView(snapshot: snapshot, context: entry.context, now: entry.date)
                }
            } else {
                WidgetNoSnapshotView()
            }
        }
        .stepJoyWidgetBackground()
        .widgetURL(WidgetDeepLink.today)
    }
}
