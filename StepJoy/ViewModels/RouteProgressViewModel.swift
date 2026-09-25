//
//  RouteProgressViewModel.swift
//  StepJoy
//
//  职责：主界面展示层的值类型（节点状态、节点展示项、线路摘要、进度展示模型）。
//  依赖：Route、RouteNode、RouteSegment。
//  被谁使用：MainViewModel 派生、MainScreen 与 RoutePickerSheet 展示。
//

import Foundation
import SwiftData

enum NodeStatus {
    case completed
    case current
    case upcoming
    case finish
}

struct NodeDisplayItem: Identifiable {
    let id: UUID
    let name: String
    let emoji: String
    let nodeDescription: String
    let distanceFromStart: Double
    let status: NodeStatus
}

struct RouteSummary: Identifiable {
    var id: UUID { route.id }
    let route: Route
    let doneDistance: Double
    let percent: Double
}

struct RouteProgressViewModel {
    let routeName: String
    let routeSummary: String
    let routeEmoji: String
    let prevName: String?
    let nextName: String?
    let nextEmoji: String?
    let nextDescription: String?
    let remaining: Double
    let overallPercent: Double
    let segmentPercent: Double
    let nodes: [NodeDisplayItem]
    let totalSteps: Int
    let totalDistance: Double
    let todaySteps: Int
    let todayDistance: Double
}

/// 节点展示构建器：集中维护“分段 + 已完成距离 → 节点展示项（含状态）”的规则，
/// 供主界面与线路选择页共用，保证两处节点状态判定一致。
enum RouteDisplayBuilder {
    /// 线路分段按 order 升序排列。
    static func sortedSegments(for route: Route) -> [RouteSegment] {
        route.segments.sorted { $0.order < $1.order }
    }

    /// 核心构建：由分段、已完成距离与“下一节点索引”生成节点展示项。
    static func nodeItems(
        segments: [RouteSegment],
        doneDistance: Double,
        nextIndex: Int?
    ) -> [NodeDisplayItem] {
        segments.enumerated().map { index, segment in
            NodeDisplayItem(
                id: segment.node.id,
                name: segment.node.name,
                emoji: segment.node.emoji,
                nodeDescription: segment.node.nodeDescription,
                distanceFromStart: segment.distanceFromStart,
                status: status(
                    index: index,
                    count: segments.count,
                    distanceFromStart: segment.distanceFromStart,
                    doneDistance: doneDistance,
                    nextIndex: nextIndex
                )
            )
        }
    }

    /// 便捷构建：直接由线路与已完成距离生成节点展示项（内部计算下一节点索引）。
    static func nodeItems(for route: Route, doneDistance: Double) -> [NodeDisplayItem] {
        let segments = sortedSegments(for: route)
        let result = ProgressCalculator().calculate(
            distance: doneDistance,
            nodeDistances: segments.map(\.distanceFromStart)
        )
        return nodeItems(
            segments: segments,
            doneDistance: doneDistance,
            nextIndex: result.nextIndex
        )
    }

    /// 关键节点索引：起点 / 上一个已到达 / 当前目标 / 终点，按“序列位置”去重。
    /// 环线首尾为同一节点实体（同一 id）时，按 id 去重会误删终点，因此必须按索引去重。
    static func keyNodeIndexes(statuses: [NodeStatus]) -> [Int] {
        guard !statuses.isEmpty else { return [] }
        let start = 0
        let previous = statuses.lastIndex(where: { $0 == .completed })
        let next = statuses.firstIndex(where: { $0 == .current })
        let end = statuses.count - 1
        var result: [Int] = []
        var seen: Set<Int> = []
        for candidate in [start, previous, next, end] {
            guard let index = candidate, index >= 0, index < statuses.count, seen.insert(index).inserted else { continue }
            result.append(index)
        }
        return result
    }

    /// 节点状态规则（与主界面保持一致）：
    /// 未开始时仅起点进行中；否则下一节点进行中、已越过的完成、终点未达为终点态、其余未达到。
    static func status(
        index: Int,
        count: Int,
        distanceFromStart: Double,
        doneDistance: Double,
        nextIndex: Int?
    ) -> NodeStatus {
        if doneDistance <= 0 {
            return index == 0 ? .current : .upcoming
        }
        if nextIndex == index { return .current }
        if distanceFromStart < doneDistance { return .completed }
        if index == count - 1 { return .finish }
        return .upcoming
    }
}
