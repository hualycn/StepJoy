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
    /// 线路库总数（含长线路章节，章节也是可单独选择的线路）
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
    /// 节点按"去重"统计：章节线路的节点是父线路节点的子集，因此只统计非章节线路，
    /// 就能得到不重复的节点集合；否则同一条长线路的节点会被父线路与各章节重复计算。
    init(routes: [Route], summaries: [RouteSummary]) {
        let summaryByRouteID = Dictionary(
            summaries.map { ($0.route.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        routeCount = routes.count
        startedRouteCount = routes.filter { (summaryByRouteID[$0.id]?.doneDistance ?? 0) > 0 }.count
        finishedRouteCount = routes.filter { route in
            guard route.totalDistance > 0 else { return false }
            return (summaryByRouteID[route.id]?.doneDistance ?? 0) >= route.totalDistance
        }.count
        totalDistance = summaries.reduce(0) { $0 + $1.doneDistance }
        totalSteps = summaries.reduce(0) { $0 + $1.totalSteps }
        leadingRoute = summaries
            .filter { $0.doneDistance > 0 }
            .max { $0.percent < $1.percent }

        var allNodes: Set<UUID> = []
        var litNodes: Set<UUID> = []
        for route in routes where route.chapterInfo == nil {
            let done = summaryByRouteID[route.id]?.doneDistance ?? 0
            for segment in route.segments {
                allNodes.insert(segment.node.id)
                // 起点节点（里程 0）在未出发时也算"已点亮"，与线路页"已点亮 n/m 个节点"口径一致。
                if segment.distanceFromStart <= done {
                    litNodes.insert(segment.node.id)
                }
            }
        }
        nodeCount = allNodes.count
        litNodeCount = litNodes.count
    }
}
