//
//  WidgetSnapshotBuilder.swift
//  StepJoy（仅 App target）
//
//  职责：把 App 内的进度、伙伴、周数据组装成一份组件快照（纯函数，便于单测锁定口径）。
//  依赖：Route、NodeDisplayItem、DailyStepRecord、RouteDisplayBuilder、CompanionDialogueEngine。
//  被谁使用：WidgetRefresher、WidgetSnapshotBuilderTests。
//
//  口径要求：所有百分比、剩余距离、已点亮节点数都必须与 App 内展示完全一致——
//  这里只做取值与组装，计算一律复用 RouteDisplayBuilder 等既有实现，不在组件侧另立一套。
//

import Foundation
import SwiftData

/// 组件快照生产器。
enum WidgetSnapshotBuilder {
    /// 生产快照所需的全部输入（由 RootTabView 从 MainViewModel 与 SwiftData 取出）。
    struct Input {
        var now: Date = .now
        var healthReadAt: Date?
        /// 是否已获得健康数据授权（false 时全部组件走"去授权"降级）。
        var isAuthorized: Bool = true
        var dailyStepGoal: Int = 6000
        var todaySteps: Int = 0
        var todayDistance: Double = 0
        var todayCalories: Double = 0
        var todayActiveMinutes: Int = 0
        /// 「今日」这几个值是不是**今天**读到过的（来自 MainViewModel.hasFreshTodayData）。
        ///
        /// 为什么快照也要看这个标记：`todaySteps` 等值是内存态，跨天后只有"当日读取成功"才会被覆盖。
        /// 在 00:00 到当天第一次成功读取之间，它们还是昨天的数字；组件按 `dayStart` 判断跨天只能兜住
        /// "条目日期和快照日期不同"的情况，一旦快照是跨天后才写的，昨天的数字就会被当成今天写进组件
        /// （组件随即以"今天日期 + 昨天步数"渲染）。这里跟随界面口径：没读到就不给数字。
        var isTodayDataFresh: Bool = true
        /// 当前选中线路；未选择时为 nil。
        var route: Route?
        /// 用户在当前线路上的累计距离（米）。
        var userDistance: Double = 0
        var progressResult: RouteProgressResult = .zero
        var nodes: [NodeDisplayItem] = []
        var weekly: [DailyStepRecord] = []
        /// 近 7 天日均距离（米），与线路页「预计完成」同源。
        var recentAverageDailyDistance: Double = 0
        /// 当前伙伴；未启用时为 nil。
        var companion: Companion?
        /// 伙伴在当前线路上的位置（米）。
        var companionDistance: Double = 0
        /// 伙伴台词；nil 时由引擎按「性格 + 场景 + 自然日」自动挑选。
        var companionDialogue: String?
        /// 全部线路（用于「换条线路走」的候选）。
        var routes: [Route] = []
        var routeSummaries: [RouteSummary] = []
        /// 走过（有进度）的线路 → 最近一次更新时间。
        ///
        /// 为什么显式传入、而不是读 `route.progress`：App 侧统一用「一次取回全部进度建索引」
        /// 的方式取数（见 MainViewModel.buildSummaries），不依赖 SwiftData 的反向关系；
        /// 这里沿用同一套取数方式，传进来的是纯数据，既稳也可测。
        var walkedRouteUpdatedAt: [UUID: Date] = [:]
        var calendar: Calendar = .current
    }

    /// 「换条线路走」组件最多展示的行数（当前线路 + 2 条候选）。
    static let maxRouteRows = 3

    static func make(_ input: Input) -> WidgetSnapshot {
        let dayStart = input.calendar.startOfDay(for: input.now)
        // 没读到今天的值时按 0 写：宁可组件显示"新的一天还没数据"，也不能把昨天的数字挂到今天名下。
        // 同时把这一位带进快照：组件据此把"未知"显示成占位，而不是确定的 0 步（见 WidgetSnapshot.hasTodayData）。
        let hasTodayData = input.isTodayDataFresh
        let today = TodaySnapshot(
            steps: hasTodayData ? input.todaySteps : 0,
            distanceM: hasTodayData ? input.todayDistance : 0,
            goal: input.dailyStepGoal,
            kcal: hasTodayData ? input.todayCalories : 0,
            activeMinutes: hasTodayData ? input.todayActiveMinutes : 0
        )

        return WidgetSnapshot(
            version: WidgetSnapshot.currentVersion,
            generatedAt: input.now,
            healthReadAt: input.healthReadAt,
            isAuthorized: input.isAuthorized,
            dayStart: dayStart,
            isTodayDataFresh: hasTodayData,
            today: today,
            journey: makeJourney(input),
            companion: makeCompanion(input),
            weekly: makeWeekly(input),
            routeCandidates: makeRouteRows(input)
        )
    }

    // MARK: - 线路

    private static func makeJourney(_ input: Input) -> JourneySnapshot? {
        guard let route = input.route else { return nil }
        let total = route.totalDistance
        // 与首页圆环、线路页「整体进度」卡共用同一口径（见 Route.overallProgressFraction），
        // 不再在组件侧另算一套，确保三处显示完全一致。
        let percent = route.overallProgressFraction(doneDistance: input.userDistance)
        let segment = RouteDisplayBuilder.segmentDisplay(
            nodes: input.nodes,
            result: input.progressResult,
            doneDistance: input.userDistance
        )

        return JourneySnapshot(
            routeName: route.name,
            routeEmoji: route.emoji,
            totalM: total,
            doneM: input.userDistance,
            percent: percent,
            litNodes: RouteDisplayBuilder.litNodeCount(input.nodes, doneDistance: input.userDistance),
            // 节点总数与 App 内同一口径（不含起点），否则组件会显示"已点亮 3/22"而 App 显示 3/21。
            totalNodes: RouteDisplayBuilder.litNodeTotal(input.nodes),
            fromNode: segment?.from.name,
            fromEmoji: segment?.from.emoji,
            toNode: segment?.to.name,
            toEmoji: segment?.to.emoji,
            segmentDoneM: segment?.covered ?? 0,
            segmentTotalM: segment?.segmentLength ?? 0,
            remainingToNextM: segment?.remaining ?? 0,
            remainingToEndM: max(total - input.userDistance, 0),
            averageDailyM: input.recentAverageDailyDistance,
            isFinished: total > 0 && input.userDistance >= total
        )
    }

    // MARK: - 伙伴

    private static func makeCompanion(_ input: Input) -> CompanionSnapshot? {
        guard let companion = input.companion, let route = input.route else { return nil }
        let dialogue = input.companionDialogue ?? CompanionDialogueEngine().dialogueForPosition(
            userDistance: input.userDistance,
            companionDistance: input.companionDistance,
            companion: companion
        )
        return CompanionSnapshot(
            name: companion.name,
            emoji: companion.type.emoji,
            gapM: input.companionDistance - input.userDistance,
            distanceM: input.companionDistance,
            userDistanceM: input.userDistance,
            routeTotalM: route.totalDistance,
            dialogue: dialogue
        )
    }

    // MARK: - 近 7 天

    private static func makeWeekly(_ input: Input) -> [WeeklyDaySnapshot] {
        let days = input.weekly.map { record in
            let today = input.calendar.isDate(record.date, inSameDayAs: input.now)
            let known = today ? input.isTodayDataFresh : record.hasData
            return WeeklyDaySnapshot(date: record.date, steps: known ? record.steps : 0,
                                     distanceM: known ? record.distance : 0, hasData: known)
        }
        return WidgetSnapshot.week(days, ending: input.now, calendar: input.calendar)
    }

    // MARK: - 换条线路走

    /// 「换条线路走」的行：第一行是当前线路，其后是候选线路。
    ///
    /// 候选规则（固定口径，便于测试）：
    /// 1. 最近走过的其他线路（按 `RouteProgress.updatedAt` 倒序）；
    /// 2. 与当前线路同难度、完成度最高的线路。
    /// 两条规则都可能选不出来（例如只走过一条线路），此时有几行展示几行。
    static func makeRouteRows(_ input: Input) -> [RouteCandidateSnapshot] {
        var rows: [RouteCandidateSnapshot] = []
        let summariesByRouteID = Dictionary(
            input.routeSummaries.map { ($0.route.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        guard let current = input.route else {
            // 还没选过线路：直接给最短的两条入门线路（按里程 + 名称排序，结果稳定）。
            return input.routes
                .sorted { ($0.totalDistance, $0.name) < ($1.totalDistance, $1.name) }
                .prefix(maxRouteRows)
                .map { row(for: $0, summariesByRouteID: summariesByRouteID) }
        }

        // 当前线路的完成度取 RouteSummary 口径（与线路库列表一致），
        // 拿不到摘要时退回按里程现算。
        let currentPercent: Double = summariesByRouteID[current.id].map {
            min(max($0.percent / 100, 0), 1)
        } ?? (current.totalDistance > 0
            ? min(max(input.userDistance / current.totalDistance, 0), 1)
            : 0)
        rows.append(
            RouteCandidateSnapshot(
                routeID: current.id,
                name: current.name,
                emoji: current.emoji,
                percent: currentPercent,
                isCurrent: true
            )
        )

        // 候选 1：最近走过的其他线路。
        let recentlyWalked = input.routes
            .filter { $0.id != current.id && input.walkedRouteUpdatedAt[$0.id] != nil }
            .sorted {
                (input.walkedRouteUpdatedAt[$0.id] ?? .distantPast)
                    > (input.walkedRouteUpdatedAt[$1.id] ?? .distantPast)
            }
            .first
        if let route = recentlyWalked {
            rows.append(row(for: route, summariesByRouteID: summariesByRouteID))
        }

        // 候选 2：同难度、完成度最高的线路（排除已入列的两条）。
        let usedIDs = Set(rows.map(\.routeID))
        let sameDifficulty = input.routes
            .filter { route in
                guard !usedIDs.contains(route.id) else { return false }
                return route.difficulty == current.difficulty
            }
            .sorted { lhs, rhs in
                percent(lhs, summariesByRouteID) > percent(rhs, summariesByRouteID)
            }
            .first
        if rows.count < maxRouteRows, let route = sameDifficulty {
            rows.append(row(for: route, summariesByRouteID: summariesByRouteID))
        }

        // 兜底：还没走过任何线路时给最短的几条，避免"换条线路走"只剩一行。
        if rows.count < maxRouteRows {
            let used = Set(rows.map(\.routeID))
            let fallback = input.routes
                .filter { !used.contains($0.id) }
                .sorted { ($0.totalDistance, $0.name) < ($1.totalDistance, $1.name) }
                .prefix(maxRouteRows - rows.count)
            for route in fallback {
                rows.append(row(for: route, summariesByRouteID: summariesByRouteID))
            }
        }

        return Array(rows.prefix(maxRouteRows))
    }

    private static func row(
        for route: Route,
        summariesByRouteID: [UUID: RouteSummary]
    ) -> RouteCandidateSnapshot {
        RouteCandidateSnapshot(
            routeID: route.id,
            name: route.name,
            emoji: route.emoji,
            percent: percent(route, summariesByRouteID),
            isCurrent: false
        )
    }

    /// 完成度 0...1（RouteSummary.percent 是 0~100 的百分比，必须先除 100）。
    private static func percent(_ route: Route, _ summariesByRouteID: [UUID: RouteSummary]) -> Double {
        if let summary = summariesByRouteID[route.id] {
            return min(max(summary.percent / 100, 0), 1)
        }
        return 0
    }
}
