//
//  JourneyStats.swift
//  StepJoy
//
//  职责：「我的旅程」的汇总统计（纯计算，无副作用）——累计里程/步数、点亮节点、走过与完成的线路。
//  依赖：Route、RouteSummary。
//  被谁使用：JourneySummaryView（菜单 → 我的旅程）。
//

import Foundation

struct JourneyStats {
    /// 主线路条数（不含长线路章节）
    let routeCount: Int
    /// 走过的线路数（进度 > 0）
    let startedRouteCount: Int
    /// 走完的线路数（进度 >= 全长）
    let finishedRouteCount: Int
    /// 已点亮的节点数（按节点去重）
    let litNodeCount: Int
    /// 线路库节点总数（按节点去重）
    let nodeCount: Int
    /// 已计入线路的累计距离（米）
    let totalDistance: Double
    /// 已计入线路的累计步数
    let totalSteps: Int
    /// 进度最高的线路（没有进度时为 nil）
    let leadingRoute: RouteSummary?

    var hasProgress: Bool { totalDistance > 0 }

    /// - Parameters:
    ///   - routes: 线路库全量线路（含章节）
    ///   - summaries: MainViewModel 汇总的线路进度
    ///
    /// 统计口径统一到「主线路」（不含长线路章节）：
    /// - 章节的节点是父线路节点的子集，若把章节也算进来，同一批节点会被重复计数；
    /// - "走过线路 4/32"里的 32 含 17 条章节，会让这个分数明显低于用户直觉。
    /// 章节的进度并没有被丢掉——它照常计入累计里程，也可以在章节自己的进度与完成庆祝里看到。
    init(routes: [Route], summaries: [RouteSummary]) {
        let summaryByRouteID = Dictionary(
            summaries.map { ($0.route.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        let mainRoutes = routes.filter { $0.chapterInfo == nil }
        let chaptersByParent = Dictionary(
            grouping: routes.filter { $0.chapterInfo != nil }
        ) { $0.chapterInfo?.parentName ?? "" }

        func doneDistance(_ route: Route) -> Double {
            summaryByRouteID[route.id]?.doneDistance ?? 0
        }

        routeCount = mainRoutes.count
        // 走过一条主线路 = 主线本身有进度，或它的任意章节有进度（用户走的是这条线的其中一段）。
        startedRouteCount = mainRoutes.filter { route in
            doneDistance(route) > 0
                || (chaptersByParent[route.name] ?? []).contains { doneDistance($0) > 0 }
        }.count
        // 走完一条主线路 = 主线本身走完（走完某一章不算走完整条线）。
        finishedRouteCount = mainRoutes.filter { route in
            guard route.totalDistance > 0 else { return false }
            return doneDistance(route) >= route.totalDistance
        }.count
        totalDistance = summaries.reduce(0) { $0 + $1.doneDistance }
        totalSteps = summaries.reduce(0) { $0 + $1.totalSteps }
        leadingRoute = summaries
            .filter { $0.doneDistance > 0 }
            .max { $0.percent < $1.percent }

        var allNodes: Set<UUID> = []
        var litNodes: Set<UUID> = []
        for route in mainRoutes {
            let segments = route.segments.sorted { $0.order < $1.order }
            let done = doneDistance(route)
            // 与首页/线路页共用同一套节点展示项与点亮口径（RouteDisplayBuilder），
            // 避免同一个节点在首页算点亮、在旅程页算未点亮。
            let nextIndex = ProgressCalculator()
                .calculate(distance: done, nodeDistances: segments.map(\.distanceFromStart))
                .nextIndex
            let items = RouteDisplayBuilder.nodeItems(
                segments: segments,
                doneDistance: done,
                nextIndex: nextIndex
            )
            // 节点总数与点亮数都不含起点（里程 0）：起点是出发位置，不是"抵达"的成果，
            // 与线路页／首页「已点亮 n/m 个节点」同一口径（见 RouteDisplayBuilder.litNodeTotal）。
            allNodes.formUnion(RouteDisplayBuilder.countableNodes(items).map(\.id))
            litNodes.formUnion(RouteDisplayBuilder.litNodes(items, doneDistance: done).map(\.id))
        }
        nodeCount = allNodes.count
        litNodeCount = litNodes.count
    }
}
