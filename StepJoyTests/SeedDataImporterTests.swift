//
//  SeedDataImporterTests.swift
//  StepJoyTests
//
//  职责：验证首次种子导入、重复导入幂等、节点数量正确。
//  依赖：SwiftData in-memory 容器、SeedDataImporter。
//  被谁使用：单元测试。
//

import XCTest
import SwiftData
@testable import StepJoy

@MainActor
final class SeedDataImporterTests: XCTestCase {

    /// 内存容器（必须由测试用例持有，原因见 TestModelContainer 的说明）。
    private var db: TestModelContainer!

    private func makeContext() throws -> ModelContext {
        db = try TestModelContainer(models: [
            RouteNode.self,
            Route.self,
            RouteSegment.self,
            RouteProgress.self,
            AppState.self, SeedMetadata.self, RouteSelectionPeriod.self,
        ])
        return db.context
    }

    func testFirstSeedInsertsAllRoutes() throws {
        let context = try makeContext()
        try SeedDataImporter.seedIfNeeded(context: context)

        let routes = try context.fetch(FetchDescriptor<Route>())
        // 21 条基础线路 + 17 条长线路章节（由 chapterSpecs 派生）
        XCTAssertEqual(routes.count, SeedData.routes.count)

        // 种子导入不创建 AppState：全局状态由 SwiftDataProgressStore.loadState() 按需创建
        // （唯一的创建点），保证「AppState 为空 → 展示 Onboarding」在首启成立。
        let states = try context.fetch(FetchDescriptor<AppState>())
        XCTAssertTrue(states.isEmpty)
    }

    func testRepeatedSeedDoesNotDuplicate() throws {
        let context = try makeContext()
        try SeedDataImporter.seedIfNeeded(context: context)
        try SeedDataImporter.seedIfNeeded(context: context)

        let routes = try context.fetch(FetchDescriptor<Route>())
        XCTAssertEqual(routes.count, SeedData.routes.count)

        let states = try context.fetch(FetchDescriptor<AppState>())
        XCTAssertTrue(states.isEmpty)
    }

    func testUniqueNodesCreatedOnce() throws {
        let context = try makeContext()
        try SeedDataImporter.seedIfNeeded(context: context)
        try SeedDataImporter.seedIfNeeded(context: context)

        let nodes = try context.fetch(FetchDescriptor<RouteNode>())
        // 节点库按名称去重共享（环线起点/终点同名节点复用同一个 RouteNode）。
        let expectedUniqueCount = Set(SeedData.routes.flatMap { $0.nodes.map(\.name) }).count
        XCTAssertEqual(nodes.count, expectedUniqueCount)
    }

    func testFirstRouteSegmentsSorted() throws {
        let context = try makeContext()
        try SeedDataImporter.seedIfNeeded(context: context)

        let definition = try XCTUnwrap(SeedData.routes.first { $0.name == "徽杭古道" })
        let routes = try context.fetch(FetchDescriptor<Route>())
        let first = routes.first { $0.name == "徽杭古道" }
        let segments = first.map { $0.segments.sorted { $0.order < $1.order } }
        XCTAssertEqual(first?.totalDistance, 20000)
        // 节点数以种子定义为准，避免线路内容增删后这里变成写死的过期数字。
        XCTAssertEqual(segments?.count, definition.nodes.count)
        XCTAssertEqual(segments?.first?.distanceFromStart, 0)
        XCTAssertEqual(segments?.last?.distanceFromStart, 20000)
    }

    func testLoopRouteSharesStartEndNode() throws {
        let context = try makeContext()
        try SeedDataImporter.seedIfNeeded(context: context)

        let routes = try context.fetch(FetchDescriptor<Route>())
        let loop = try XCTUnwrap(routes.first { $0.name == "北京三环" })
        let segments = loop.segments.sorted { $0.order < $1.order }
        // 环线起点与终点为同一节点实体（同名节点复用）：显示层必须按位置区分，不得按 id 去重/查找。
        XCTAssertEqual(segments.first?.node.id, segments.last?.node.id)
        XCTAssertEqual(segments.first?.distanceFromStart, 0)
        XCTAssertEqual(segments.last?.distanceFromStart, loop.totalDistance)
        let nodes = RouteDisplayBuilder.nodeItems(segments: segments, doneDistance: 0, nextIndex: 1)
        let definition = try XCTUnwrap(SeedData.routes.first { $0.name == loop.name })
        XCTAssertEqual(nodes.first?.emoji, definition.nodes.first?.emoji)
        XCTAssertEqual(nodes.last?.emoji, definition.nodes.last?.emoji)
        XCTAssertEqual(nodes.last?.nodeDescription, definition.nodes.last?.description)
        try context.fetch(FetchDescriptor<SeedMetadata>()).first?.version = "old"
        try SeedDataImporter.seedIfNeeded(context: context)
        XCTAssertEqual(segments.first?.displayDescription, definition.nodes.first?.description)
        XCTAssertEqual(segments.last?.displayDescription, definition.nodes.last?.description)
    }

    func testSeedNodesHaveValidCoordinates() throws {
        let nodes = SeedData.routes.flatMap { $0.nodes }
        XCTAssertFalse(nodes.isEmpty, "内置线路节点不应为空")
        for node in nodes {
            let lat = try XCTUnwrap(node.latitude, "\(node.name) 缺少纬度")
            let lon = try XCTUnwrap(node.longitude, "\(node.name) 缺少经度")
            XCTAssertTrue((-90...90).contains(lat), "\(node.name) 纬度越界: \(lat)")
            XCTAssertTrue((-180...180).contains(lon), "\(node.name) 经度越界: \(lon)")
        }
    }

    /// 内容一致性（对应 support/validate_routes.py 的检查）：
    /// 里程严格递增、末节点等于总里程，且相邻节点的直线距离不得超过声明段长
    /// —— 直线比路还长在物理上不可能，说明坐标放错或里程写小，会直接表现为地图上的位置错误。
    func testRouteContentIsGeometricallyConsistent() throws {
        for route in SeedData.routes {
            let nodes = route.nodes
            XCTAssertGreaterThanOrEqual(nodes.count, 2, "\(route.name) 节点不足 2 个")
            XCTAssertEqual(nodes.first?.distanceFromStart, 0, "\(route.name) 首节点里程应为 0")
            XCTAssertEqual(nodes.last?.distanceFromStart, route.totalDistance, "\(route.name) 末节点里程应等于总里程")

            for index in 0..<(nodes.count - 1) {
                let current = nodes[index]
                let next = nodes[index + 1]
                let segment = next.distanceFromStart - current.distanceFromStart
                XCTAssertGreaterThan(segment, 0, "\(route.name): \(current.name)→\(next.name) 里程非递增")

                let straight = Self.distanceInKilometers(from: current, to: next)
                XCTAssertLessThanOrEqual(
                    straight,
                    segment / 1000 * 1.2,
                    "\(route.name): \(current.name)→\(next.name) 直线 \(straight) km 超过声明段长 \(segment / 1000) km，坐标疑似错误"
                )
            }
        }
    }

    /// 两点间大圆距离（公里）
    private static func distanceInKilometers(from a: SeedNodeDefinition, to b: SeedNodeDefinition) -> Double {
        guard let lat1 = a.latitude, let lon1 = a.longitude,
              let lat2 = b.latitude, let lon2 = b.longitude else { return 0 }
        let radius = 6371.0
        let dLat = (lat2 - lat1) * .pi / 180
        let dLon = (lon2 - lon1) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1 * .pi / 180) * cos(lat2 * .pi / 180) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * radius * asin(min(1, sqrt(h)))
    }

    func testImportedNodesCarryCoordinates() throws {
        let context = try makeContext()
        try SeedDataImporter.seedIfNeeded(context: context)

        let nodes = try context.fetch(FetchDescriptor<RouteNode>())
        let expectedUniqueCount = Set(SeedData.routes.flatMap { $0.nodes.map(\.name) }).count
        XCTAssertEqual(nodes.count, expectedUniqueCount)
        // 导入后的节点应携带坐标（种子全部有坐标）。
        let nodesWithCoords = nodes.filter { $0.latitude != nil && $0.longitude != nil }
        XCTAssertEqual(nodesWithCoords.count, nodes.count)
    }
}
