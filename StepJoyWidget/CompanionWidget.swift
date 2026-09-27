//
//  CompanionWidget.swift
//  StepJoyWidget（组件扩展 target）
//
//  职责：「伙伴差距」组件定义（小 / 中 / 锁屏圆 / 锁屏矩形 / 锁屏行内）。
//  依赖：WidgetKit、StepJoyTimelineProvider、CompanionViews。
//  被谁使用：StepJoyWidgetBundle。
//

import SwiftUI
import WidgetKit

struct CompanionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: StepJoyWidgetKind.companion,
            provider: StepJoyTimelineProvider(kind: StepJoyWidgetKind.companion)
        ) { entry in
            CompanionWidgetView(entry: entry)
        }
        .configurationDisplayName("伙伴差距")
        .description("阿步在你前面还是后面、差多少，还有它想说的话。")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline,
        ])
    }
}

struct CompanionWidgetView: View {
    let entry: StepJoyTimelineEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                switch family {
                case .accessoryCircular:
                    CompanionAccessoryCircularView(snapshot: snapshot)
                case .accessoryRectangular:
                    CompanionAccessoryRectangularView(snapshot: snapshot)
                case .accessoryInline:
                    CompanionAccessoryInlineView(snapshot: snapshot)
                case .systemSmall:
                    CompanionSmallView(snapshot: snapshot)
                default:
                    CompanionMediumView(snapshot: snapshot)
                }
            } else {
                WidgetNoSnapshotView()
            }
        }
        .stepJoyWidgetBackground()
        .widgetURL(WidgetDeepLink.companion)
    }
}
