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

    private func makeContext() throws -> ModelContext {
        let schema = Schema([
            RouteNode.self,
            Route.self,
            RouteSegment.self,
            RouteProgress.self,
            AppState.self,
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        return container.mainContext
    }

    func testFirstSeedInsertsFifteenRoutes() throws {
        let context = try makeContext()
        try SeedDataImporter.seedIfNeeded(context: context)

        let routes = try context.fetch(FetchDescriptor<Route>())
        XCTAssertEqual(routes.count, 15)

        let states = try context.fetch(FetchDescriptor<AppState>())
        XCTAssertEqual(states.count, 1)
        // 首次安装不默认选线：由用户在主页右上角主动选择。
        XCTAssertNil(states.first?.currentRoute)
    }

    func testRepeatedSeedDoesNotDuplicate() throws {
        let context = try makeContext()
        try SeedDataImporter.seedIfNeeded(context: context)
        try SeedDataImporter.seedIfNeeded(context: context)

        let routes = try context.fetch(FetchDescriptor<Route>())
        XCTAssertEqual(routes.count, 15)

        let states = try context.fetch(FetchDescriptor<AppState>())
        XCTAssertEqual(states.count, 1)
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

        let routes = try context.fetch(FetchDescriptor<Route>())
        let first = routes.first { $0.name == "徽杭古道" }
        let segments = first.map { $0.segments.sorted { $0.order < $1.order } }
        XCTAssertEqual(first?.totalDistance, 20000)
        XCTAssertEqual(segments?.count, 8)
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
    }

    func testSeedNodesHaveValidCoordinates() throws {
        let nodes = SeedData.routes.flatMap { $0.nodes }
        XCTAssertEqual(nodes.count, 196)
        for node in nodes {
            let lat = try XCTUnwrap(node.latitude, "\(node.name) 缺少纬度")
            let lon = try XCTUnwrap(node.longitude, "\(node.name) 缺少经度")
            XCTAssertTrue((-90...90).contains(lat), "\(node.name) 纬度越界: \(lat)")
            XCTAssertTrue((-180...180).contains(lon), "\(node.name) 经度越界: \(lon)")
        }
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