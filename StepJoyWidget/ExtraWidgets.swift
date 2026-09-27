//
//  ExtraWidgets.swift
//  StepJoyWidget（组件扩展 target）
//
//  职责：「下一站」「近 7 天」「换条线路走」三个 P1 组件定义。
//  依赖：WidgetKit、AppIntents、StepJoyTimelineProvider、ExtraWidgetViews。
//  被谁使用：StepJoyWidgetBundle。
//

import AppIntents
import SwiftUI
import WidgetKit

// MARK: - 下一站

struct NextStopWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: StepJoyWidgetKind.nextStop,
            provider: StepJoyTimelineProvider(kind: StepJoyWidgetKind.nextStop)
        ) { entry in
            NextStopWidgetView(entry: entry)
        }
        .configurationDisplayName("下一站")
        .description("离下一站还有多远，小尺寸也能一眼看完。")
        .supportedFamilies([.systemSmall])
    }
}

struct NextStopWidgetView: View {
    let entry: StepJoyTimelineEntry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                NextStopSmallView(snapshot: snapshot)
            } else {
                WidgetNoSnapshotView()
            }
        }
        .stepJoyWidgetBackground()
        .widgetURL(WidgetDeepLink.journey)
    }
}

// MARK: - 近 7 天

struct WeeklyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: StepJoyWidgetKind.weekly,
            provider: StepJoyTimelineProvider(kind: StepJoyWidgetKind.weekly)
        ) { entry in
            WeeklyWidgetView(entry: entry)
        }
        .configurationDisplayName("近 7 天")
        .description("这一周每天走了多少，右上角可切换步数与距离。")
        .supportedFamilies([.systemMedium])
    }
}

struct WeeklyWidgetView: View {
    let entry: StepJoyTimelineEntry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                WeeklyMediumView(snapshot: snapshot, context: entry.context) {
                    Button(intent: ToggleWeeklyMetricIntent()) {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.system(size: 9, weight: .bold))
                            // 显示"切过去会看到什么"，而不是当前口径，语义更直接。
                            Text(entry.context.weeklyMetric.toggled.title)
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(WidgetTheme.accentText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(WidgetTheme.accent.opacity(0.16))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            } else {
                WidgetNoSnapshotView()
            }
        }
        .stepJoyWidgetBackground()
        .widgetURL(WidgetDeepLink.today)
    }
}

// MARK: - 换条线路走

struct RoutePickerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: StepJoyWidgetKind.routePicker,
            provider: StepJoyTimelineProvider(kind: StepJoyWidgetKind.routePicker)
        ) { entry in
            RoutePickerWidgetView(entry: entry)
        }
        .configurationDisplayName("换条线路走")
        .description("看看还有哪条线路，点一下去线路库切换。")
        .supportedFamilies([.systemMedium])
    }
}

struct RoutePickerWidgetView: View {
    let entry: StepJoyTimelineEntry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                RoutePickerMediumView(snapshot: snapshot)
            } else {
                WidgetNoSnapshotView()
            }
        }
        .stepJoyWidgetBackground()
        .widgetURL(WidgetDeepLink.routePicker)
    }
}
