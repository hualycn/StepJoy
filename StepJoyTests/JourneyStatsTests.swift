//
//  JourneyStatsTests.swift
//  StepJoyTests
//
//  职责：验证「我的旅程」汇总口径：章节节点不重复计数、起点不计入点亮、累计值与线路计数正确。
//  依赖：JourneyStats、Route / RouteNode / RouteSegment、RouteSummary。
//  被谁使用：单元测试。
//

import XCTest
@testable import StepJoy

final class JourneyStatsTests: XCTestCase {

    private func makeNode(_ name: String) -> RouteNode {
        RouteNode(name: name)
    }

    private func makeRoute(
        name: String,
        totalKilometers: Double,
        nodes: [RouteNode],
        distances: [Double],
        chapter: RouteChapterInfo? = nil
    ) -> Route {
        let route = Route(
            name: name,
            totalDistance: totalKilometers * 1000,
            chapterInfo: chapter
        )
        route.segments = zip(nodes, distances).enumerated().map { index, pair in
            RouteSegment(order: index, distanceFromStart: pair.1 * 1000, route: route, node: pair.0)
        }
        return route
    }

    private func summary(_ route: Route, doneKilometers: Double, steps: Int) -> RouteSummary {
        let done = doneKilometers * 1000
        let percent = route.totalDistance > 0 ? min(done / route.totalDistance * 100, 100) : 0
        return RouteSummary(route: route, doneDistance: done, percent: percent, totalSteps: steps)
    }

    /// 章节线路的节点是父线路节点的子集：节点总数/点亮数必须按节点去重，不重复计算。
    func testChapterNodesAreNotDoubleCounted() {
        let nodes = (0..<5).map { makeNode("节点\($0)") }
        let parent = makeRoute(
            name: "长线路",
            totalKilometers: 40,
            nodes: nodes,
            distances: [0, 10, 20, 30, 40]
        )
        let chapter = makeRoute(
            name: "长线路·第1/2章 前段",
            totalKilometers: 20,
            nodes: [nodes[0], nodes[1], nodes[2]],
            distances: [0, 10, 20],
            chapter: RouteChapterInfo(parentName: "长线路", index: 1, count: 2)
        )

        let stats = JourneyStats(
            routes: [parent, chapter],
            summaries: [summary(parent, doneKilometers: 0, steps: 0), summary(chapter, doneKilometers: 0, steps: 0)]
        )

        // 分母同样不含起点：父线路 5 个节点（0/10/20/30/40）里可点亮的是 4 个。
        XCTAssertEqual(stats.nodeCount, 4, "章节节点是父线路的子集，不应重复计入；起点不计入分母")
        XCTAssertEqual(stats.litNodeCount, 0, "起点是出发位置，未出发时没有任何节点算已点亮")
        // 统计口径统一到主线路：章节不计入"走过/走完线路"的分母。
        XCTAssertEqual(stats.routeCount, 1)
        XCTAssertEqual(stats.startedRouteCount, 0)
        XCTAssertFalse(stats.hasProgress)
    }

    /// 点亮节点随进度增长；累计里程/步数按各线路汇总；完成线路按全长判断。
    func testProgressAggregation() {
        let longNodes = (0..<5).map { makeNode("长线节点\($0)") }
        let longRoute = makeRoute(
            name: "长线路",
            totalKilometers: 40,
            nodes: longNodes,
            distances: [0, 10, 20, 30, 40]
        )
        let shortNodes = (0..<3).map { makeNode("短线节点\($0)") }
        let shortRoute = makeRoute(
            name: "短线路",
            totalKilometers: 20,
            nodes: shortNodes,
            distances: [0, 10, 20]
        )

        let stats = JourneyStats(
            routes: [longRoute, shortRoute],
            summaries: [
                summary(longRoute, doneKilometers: 25, steps: 30_000),
                summary(shortRoute, doneKilometers: 20, steps: 25_000),
            ]
        )

        XCTAssertEqual(stats.totalDistance, 45_000, accuracy: 0.001)
        XCTAssertEqual(stats.totalSteps, 55_000)
        XCTAssertEqual(stats.startedRouteCount, 2)
        XCTAssertEqual(stats.finishedRouteCount, 1, "只有短线路走完")
        // 起点（里程 0）不计入点亮：长线路走到 25km 点亮 10/20 两个节点（30/40 未到）；
        // 短线路走完点亮 10/20 两个节点，合计 4/6（分母同样不含起点）。
        XCTAssertEqual(stats.litNodeCount, 4)
        XCTAssertEqual(stats.nodeCount, 6)
        XCTAssertEqual(stats.leadingRoute?.route.name, "短线路", "完成度最高的是走完的短线路")
    }
}
