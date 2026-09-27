//
//  JourneyWidget.swift
//  StepJoyWidget（组件扩展 target）
//
//  职责：「在路上」组件定义（中 / 大 / 锁屏矩形 / 锁屏行内）。
//  依赖：WidgetKit、StepJoyTimelineProvider、JourneyViews。
//  被谁使用：StepJoyWidgetBundle。
//

import SwiftUI
import WidgetKit

struct JourneyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: StepJoyWidgetKind.journey,
            provider: StepJoyTimelineProvider(kind: StepJoyWidgetKind.journey)
        ) { entry in
            JourneyWidgetView(entry: entry)
        }
        .configurationDisplayName("在路上")
        .description("走到哪条线路的哪一段、离下一站还有多远。")
        .supportedFamilies([
            .systemMedium,
            .systemLarge,
            .accessoryRectangular,
            .accessoryInline,
        ])
    }
}

struct JourneyWidgetView: View {
    let entry: StepJoyTimelineEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                switch family {
                case .accessoryRectangular:
                    JourneyAccessoryRectangularView(snapshot: snapshot)
                case .accessoryInline:
                    JourneyAccessoryInlineView(snapshot: snapshot)
                case .systemLarge:
                    JourneyLargeView(snapshot: snapshot, now: entry.date)
                default:
                    JourneyMediumView(snapshot: snapshot)
                }
            } else {
                WidgetNoSnapshotView()
            }
        }
        .stepJoyWidgetBackground()
        .widgetURL(WidgetDeepLink.journey)
    }
}
