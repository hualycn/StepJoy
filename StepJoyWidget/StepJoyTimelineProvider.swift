//
//  StepJoyTimelineProvider.swift
//  StepJoyWidget（组件扩展 target）
//
//  职责：组件的时间线数据源——读取 App Group 快照，生成「当前 / 晚间 / 次日归零」三条 entry。
//  依赖：WidgetKit、WidgetSnapshotStore、WidgetTimelinePlan、WidgetPreferences。
//  被谁使用：六个组件定义。
//
//  注意：扩展这里**不读 HealthKit、不写 SwiftData**，只读主 App 写入的快照；
//  提供商不持有任何可变状态，`kind` 只用于计算 Smart Stack 的相关度。
//

import SwiftUI
import WidgetKit

/// 一条时间线条目。
struct StepJoyTimelineEntry: TimelineEntry {
    let date: Date
    /// 主 App 写入的快照；nil 表示用户还没打开过 App 或 App Group 不可用。
    let snapshot: WidgetSnapshot?
    /// 该条目对应的用户偏好与时段（晚间文案切换）。
    let context: WidgetRenderContext
    var relevance: TimelineEntryRelevance?
}

/// 通用时间线提供商：六个组件共用，只是 kind 不同。
struct StepJoyTimelineProvider: TimelineProvider {
    let kind: String

    func placeholder(in context: Context) -> StepJoyTimelineEntry {
        StepJoyTimelineEntry(
            date: .now,
            snapshot: WidgetPreviewData.snapshot(),
            context: renderContext(isEvening: false),
            relevance: nil
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (StepJoyTimelineEntry) -> Void) {
        completion(entry(for: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StepJoyTimelineEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetSnapshotStore.load()
        let plans = WidgetTimelinePlan.entries(now: now, snapshot: snapshot)
        let entries = plans.map { plan in
            StepJoyTimelineEntry(
                date: plan.date,
                // 跨天条目按 0 步渲染：组件不联网，不能显示"昨天步数 + 今天日期"。
                snapshot: snapshot.map { $0.resolved(entryDate: plan.date) },
                context: renderContext(isEvening: plan.isEvening),
                relevance: relevance(for: plan.date, snapshot: snapshot)
            )
        }
        completion(Timeline(entries: entries, policy: .after(WidgetTimelinePlan.nextRefresh(after: now))))
    }

    // MARK: - 私有

    private func entry(for date: Date) -> StepJoyTimelineEntry {
        let snapshot = WidgetSnapshotStore.load()
        let hour = Calendar.current.component(.hour, from: date)
        return StepJoyTimelineEntry(
            date: date,
            snapshot: snapshot.map { $0.resolved(entryDate: date) },
            context: renderContext(isEvening: hour >= WidgetTimelinePlan.eveningHour),
            relevance: relevance(for: date, snapshot: snapshot)
        )
    }

    private func renderContext(isEvening: Bool) -> WidgetRenderContext {
        WidgetRenderContext(
            isEvening: isEvening,
            hideLockScreenSteps: WidgetPreferences.hideLockScreenSteps(),
            weeklyMetric: WidgetPreferences.weeklyMetric()
        )
    }

    /// Smart Stack 相关度：早上优先推今日步数，伙伴领先时优先推伙伴组件。
    private func relevance(for date: Date, snapshot: WidgetSnapshot?) -> TimelineEntryRelevance? {
        guard snapshot != nil else { return nil }
        let hour = Calendar.current.component(.hour, from: date)
        switch kind {
        case StepJoyWidgetKind.todaySteps:
            let score: Float = (5..<12).contains(hour) ? 80 : 30
            return TimelineEntryRelevance(score: score, duration: 3600)
        case StepJoyWidgetKind.companion:
            let isBehind = (snapshot?.companion?.gapM ?? 0) > 100
            return TimelineEntryRelevance(score: isBehind ? 70 : 20, duration: 3600)
        case StepJoyWidgetKind.journey:
            return TimelineEntryRelevance(score: 60, duration: 3600)
        default:
            return nil
        }
    }
}

/// 组件容器背景：首页 family 用暖白卡片；锁屏 family 必须透明
/// （锁屏由系统绘制活力色底，自己铺色会变成一块突兀的深色方块）。
struct StepJoyWidgetBackground: ViewModifier {
    @Environment(\.widgetFamily) private var family

    func body(content: Content) -> some View {
        switch family {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
            content.containerBackground(for: .widget) { Color.clear }
        default:
            content.containerBackground(for: .widget) { WidgetTheme.card }
        }
    }
}

extension View {
    /// 组件统一容器背景。
    func stepJoyWidgetBackground() -> some View {
        modifier(StepJoyWidgetBackground())
    }
}
