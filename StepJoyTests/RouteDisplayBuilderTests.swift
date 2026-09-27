//
//  RouteDisplayBuilderTests.swift
//  StepJoyTests
//
//  职责：验证节点展示构建与关键节点选取在环线（首尾同一节点实体）场景下的行为。
//  依赖：StepJoy.RouteDisplayBuilder、Route/RouteNode/RouteSegment。
//

import XCTest
@testable import StepJoy

@MainActor
final class RouteDisplayBuilderTests: XCTestCase {

    /// 构造一条环线：起点与终点指向同一个 RouteNode 实体（与 SeedDataImporter 的节点复用行为一致）。
    private func makeLoopRoute() -> (route: Route, segments: [RouteSegment], startEndNode: RouteNode) {
        let route = Route(name: "环线", summary: "", emoji: "", totalDistance: 6000, difficulty: .easy)
        let startEnd = RouteNode(name: "起终点", emoji: "📍", nodeDescription: "", latitude: 30.0, longitude: 114.0)
        let middle = RouteNode(name: "中点", emoji: "🏔️", nodeDescription: "", latitude: 30.1, longitude: 114.1)

        var segments: [RouteSegment] = []
        for (order, distance) in [0.0, 3000, 6000].enumerated() {
            let node = order == 1 ? middle : startEnd
            let segment = RouteSegment(order: order, distanceFromStart: distance, route: route, node: node)
            segments.append(segment)
            route.segments.append(segment)
        }
        return (route, segments, startEnd)
    }

    func testLoopNodeItemsShareSameIDAtBothEnds() {
        let (_, segments, _) = makeLoopRoute()
        let items = RouteDisplayBuilder.nodeItems(segments: segments, doneDistance: 0, nextIndex: 0)
        XCTAssertEqual(items.count, 3)
        // 环线首尾同一节点实体 → id 相同；显示层必须以位置（索引）作为身份，不得按 id 去重/查找。
        XCTAssertEqual(items.first?.id, items.last?.id)
    }

    func testLoopStartStatusIsCurrentBeforeStarting() {
        let (_, segments, _) = makeLoopRoute()
        let items = RouteDisplayBuilder.nodeItems(segments: segments, doneDistance: 0, nextIndex: 0)
        XCTAssertEqual(items[0].status, .current)
        XCTAssertEqual(items[1].status, .upcoming)
        XCTAssertEqual(items[2].status, .upcoming)
    }

    func testLoopFinishStatusWhenCompleted() {
        let (_, segments, _) = makeLoopRoute()
        let items = RouteDisplayBuilder.nodeItems(segments: segments, doneDistance: 6000, nextIndex: nil)
        XCTAssertEqual(items[0].status, .completed)
        XCTAssertEqual(items[1].status, .completed)
        XCTAssertEqual(items[2].status, .finish)
    }

    // MARK: - 关键节点索引（按位置去重，环线不丢终点）

    func testKeyNodeIndexesKeepsStartAndEndForLoop() {
        // 环线行程中：起点（已完成）、当前目标与终点必须同时保留，即使首尾为同一节点实体。
        let statuses: [NodeStatus] = [.completed, .completed, .current, .upcoming, .finish]
        // 0=起点，1=上一个已到达节点，2=当前目标，4=终点。
        XCTAssertEqual(RouteDisplayBuilder.keyNodeIndexes(statuses: statuses), [0, 1, 2, 4])
    }

    func testKeyNodeIndexesAtStartDedupesByPosition() {
        // 未开始时起点即当前目标：按位置去重只保留一次，终点仍保留。
        let statuses: [NodeStatus] = [.current, .upcoming, .upcoming, .finish]
        XCTAssertEqual(RouteDisplayBuilder.keyNodeIndexes(statuses: statuses), [0, 3])
    }

    func testKeyNodeIndexesNearEnd() {
        // 接近终点：起点、上一站、当前目标、终点。
        let statuses: [NodeStatus] = [.completed, .completed, .current, .finish]
        XCTAssertEqual(RouteDisplayBuilder.keyNodeIndexes(statuses: statuses), [0, 1, 2, 3])
    }

    func testKeyNodeIndexesEmpty() {
        XCTAssertEqual(RouteDisplayBuilder.keyNodeIndexes(statuses: []), [])
    }

    // MARK: - 伙伴标记与节点标记重叠

    func testCompanionOverlapsNodeMarker() {
        let distances = [0.0, 3_000, 6_000]
        // 正好停在节点上、或误差在容差内 → 视为重叠（地图上会把伙伴标记挪开一点）。
        XCTAssertTrue(RouteDisplayBuilder.overlapsNodeMarker(distance: 3_000, nodeDistances: distances))
        XCTAssertTrue(RouteDisplayBuilder.overlapsNodeMarker(distance: 3_100, nodeDistances: distances))
        // 离开节点超过容差 → 不重叠。
        XCTAssertFalse(RouteDisplayBuilder.overlapsNodeMarker(distance: 3_500, nodeDistances: distances))
    }
}
