//
//  WidgetPreviewData.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：组件画廊/占位预览用的示例快照（数值取自设计稿，与 docs/桌面组件原型.html 一致）。
//  依赖：WidgetSnapshot。
//  被谁使用：组件 TimelineProvider 的 placeholder、App 的 DEBUG 组件预览页。
//
//  只在"还没有真实数据"或 DEBUG 预览时使用，正式渲染一律取 App Group 里的真实快照。
//

import Foundation

enum WidgetPreviewData {
    /// 一份完整的示例快照：318 川藏线 62%、今日 7,412 步已达标、阿步领先 1.2 km。
    static func snapshot(now: Date = .now, calendar: Calendar = .current) -> WidgetSnapshot {
        let dayStart = calendar.startOfDay(for: now)
        let weeklySteps = [6210, 7305, 4890, 8120, 6640, 9410, 7412]
        let weekly = weeklySteps.enumerated().compactMap { index, steps -> WeeklyDaySnapshot? in
            guard let date = calendar.date(byAdding: .day, value: index - (weeklySteps.count - 1), to: dayStart) else {
                return nil
            }
            return WeeklyDaySnapshot(date: date, steps: steps, distanceM: Double(steps) * 0.00073 * 1000)
        }

        return WidgetSnapshot(
            version: WidgetSnapshot.currentVersion,
            generatedAt: now,
            isAuthorized: true,
            dayStart: dayStart,
            isTodayDataFresh: true,
            today: TodaySnapshot(steps: 7412, distanceM: 5400, goal: 6000, kcal: 268, activeMinutes: 32),
            journey: JourneySnapshot(
                routeName: "318川藏线",
                routeEmoji: "🚵",
                totalM: 2_140_000,
                doneM: 1_326_600,
                percent: 0.62,
                litNodes: 17,
                totalNodes: 27,
                fromNode: "怒江七十二拐",
                fromEmoji: "🌀",
                toNode: "八宿·然乌湖",
                toEmoji: "🌊",
                segmentDoneM: 127_600,
                segmentTotalM: 152_000,
                remainingToNextM: 24_400,
                remainingToEndM: 813_400,
                averageDailyM: 5050,
                isFinished: false
            ),
            companion: CompanionSnapshot(
                name: "阿步",
                emoji: "🦊",
                gapM: 1200,
                distanceM: 1_327_800,
                userDistanceM: 1_326_600,
                routeTotalM: 2_140_000,
                dialogue: "嘿嘿，我在然乌湖等你哦～"
            ),
            weekly: weekly,
            routeCandidates: [
                RouteCandidateSnapshot(routeID: UUID(), name: "318川藏线", emoji: "🚵", percent: 0.62, isCurrent: true),
                RouteCandidateSnapshot(routeID: UUID(), name: "环青海湖", emoji: "🚴", percent: 0.18, isCurrent: false),
                RouteCandidateSnapshot(routeID: UUID(), name: "漓江精华", emoji: "⛵", percent: 1.0, isCurrent: false),
            ]
        )
    }
}
