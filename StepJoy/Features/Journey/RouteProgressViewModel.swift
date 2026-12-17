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
    /// 完成度百分比（0~100，不是 0~1 的比例）
    let percent: Double
    /// 该线路累计步数（「我的旅程」汇总累计步数用）
    let totalSteps: Int
}

struct RouteProgressViewModel {
    /// 上一个已到达节点名（未开始为 nil）
    let prevName: String?
    /// 下一个目标节点名（已完成为 nil）
    let nextName: String?
    /// 距下一个节点的剩余距离（米）
    let remaining: Double
    /// 全部节点展示项（含状态）
    let nodes: [NodeDisplayItem]
}

/// 当前路段展示项（线路页「当前路段」卡片用）：上一个节点 → 下一个节点、段内进度与剩余。
struct SegmentDisplayItem {
    /// 上一个已到达节点（本段起点）
    let from: NodeDisplayItem
    /// 下一个目标节点（本段终点）
    let to: NodeDisplayItem
    /// 本段起点在整条线路中的节点序号（0 起）
    let fromIndex: Int
    /// 本段终点在整条线路中的节点序号（0 起）
    let toIndex: Int
    /// 本段总长（米）
    let segmentLength: Double
    /// 本段已走（米）
    let covered: Double
    /// 本段完成度（0~100）
    let percent: Double
    /// 距下一节点剩余（米）
    let remaining: Double
    /// 是否已抵达终点
    let isFinished: Bool
}

/// 节点展示构建器：集中维护“分段 + 已完成距离 → 节点展示项（含状态）”的规则，
/// 供主界面与线路选择页共用，保证两处节点状态判定一致。
enum RouteDisplayBuilder {
    /// 由节点列表与进度结果派生「当前路段」展示项。
    /// 已抵达终点时 nextIndex 为 nil，此时回落到最后一段并标记 isFinished，保证卡片不会突然消失。
    /// - Returns: 节点不足两个、或索引越界时返回 nil。
    static func segmentDisplay(
        nodes: [NodeDisplayItem],
        result: RouteProgressResult,
        doneDistance: Double
    ) -> SegmentDisplayItem? {
        guard nodes.count >= 2 else { return nil }
        let lastIndex = nodes.count - 1
        let isFinished = result.nextIndex == nil
        let toIndex = result.nextIndex ?? lastIndex
        guard nodes.indices.contains(toIndex) else { return nil }
        let fromIndex = min(max(result.prevIndex ?? 0, 0), max(toIndex - 1, 0))
        guard nodes.indices.contains(fromIndex) else { return nil }

        let from = nodes[fromIndex]
        let to = nodes[toIndex]
        let segmentLength = max(to.distanceFromStart - from.distanceFromStart, 0)
        // 同里程节点（线路数据里首尾同址等情况）会算出零长段，此时按"是否已越过该点"取值，
        // 避免出现"已走 0 m 但进度 100%"的矛盾显示。
        let percent: Double
        if segmentLength > 0 {
            percent = min(max(result.segmentPercent, 0), 100)
        } else {
            percent = doneDistance >= to.distanceFromStart ? 100 : 0
        }
        return SegmentDisplayItem(
            from: from,
            to: to,
            fromIndex: fromIndex,
            toIndex: toIndex,
            segmentLength: segmentLength,
            covered: min(max(doneDistance - from.distanceFromStart, 0), segmentLength),
            percent: percent,
            remaining: max(result.remaining, 0),
            isFinished: isFinished
        )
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
                emoji: segment.displayEmoji ?? segment.node.emoji,
                nodeDescription: segment.displayDescription ?? segment.node.nodeDescription,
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

    /// 已点亮节点数：**里程已经走过**的途中节点（不含起点，含走完的终点）。
    ///
    /// 起点是"出发位置"而不是走出来的成果：一步没走就显示「已点亮 1/22」会让用户
    /// 以为数据出错，所以起点不计入点亮数。分母必须配 `litNodeTotal`（同样不含起点），
    /// 否则走完全程会显示「21/22」这种看起来没走完的数字。
    ///
    /// 首页「已点亮节点」、线路页地图标题、「我的旅程」、桌面组件四处共用这一份口径。
    /// 这里刻意不用「节点状态」判断：终点位是独立的 `.finish` 展示态（🏁），
    /// 若按"completed/current"计数，走完全程反而会显示「已点亮 8/9」；
    /// 而正在前往的"当前目标"也不该提前占一个已点亮名额。
    static func litNodeCount(_ nodes: [NodeDisplayItem], doneDistance: Double) -> Int {
        litNodes(nodes, doneDistance: doneDistance).count
    }

    /// 线路可被点亮的节点总数（不含起点）：与 `litNodeCount` 配对展示，如「3/21」。
    static func litNodeTotal(_ nodes: [NodeDisplayItem]) -> Int {
        litNodeTotal(nodeCount: nodes.count)
    }

    /// 只拿到节点条数时的同一口径（线路列表等只有 `Route` 的地方用），避免各处再写一遍 `- 1`。
    static func litNodeTotal(nodeCount: Int) -> Int {
        max(nodeCount - 1, 0)
    }

    /// 可点亮的节点：除起点（里程 0）之外的全部节点。
    ///
    /// 按里程判断而不是按数组下标：节点列表始终按行进顺序排列，起点里程恒为 0，
    /// 用里程表达"排除起点"不依赖调用方传入的顺序。
    static func countableNodes(_ nodes: [NodeDisplayItem]) -> [NodeDisplayItem] {
        nodes.filter { $0.distanceFromStart > 0 }
    }

    /// 已点亮节点列表（口径见 litNodeCount）。
    /// 「我的旅程」需要按节点 id 跨线路去重，所以这里同时暴露列表版本，避免再写一遍判断条件。
    static func litNodes(_ nodes: [NodeDisplayItem], doneDistance: Double) -> [NodeDisplayItem] {
        countableNodes(nodes).filter { $0.distanceFromStart <= doneDistance }
    }

    /// 伙伴是否正好停在与某个线路节点相同的里程上（默认 120 m 内视为重叠）。
    /// 地图上两者都锚在同一个坐标，重叠时伙伴标记会把节点旗号完全压住（看起来像"标记乱了"）。
    static func overlapsNodeMarker(
        distance: Double,
        nodeDistances: [Double],
        tolerance: Double = 120
    ) -> Bool {
        nodeDistances.contains { abs($0 - distance) <= tolerance }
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
        // 里程正好落在节点上（doneDistance == 该节点里程）同样算已到达：
        // 此前用严格小于，会把"刚好走到节点"显示成未到达。
        // 终点位保留 .finish（终点标记与"全线走完"的视觉都由它驱动），因此排除最后一个节点。
        if distanceFromStart <= doneDistance, index != count - 1 { return .completed }
        if index == count - 1 { return .finish }
        return .upcoming
    }
}
