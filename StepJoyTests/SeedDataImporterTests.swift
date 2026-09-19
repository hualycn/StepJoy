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
        XCTAssertNotNil(states.first?.currentRoute)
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
}