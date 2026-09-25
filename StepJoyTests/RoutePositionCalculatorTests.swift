//
//  RoutePositionCalculatorTests.swift
//  StepJoyTests
//
//  职责：验证虚拟位置插值（起点/中段/末点/越界钳制/缺坐标降级）。
//  依赖：StepJoy.RoutePositionCalculator。
//

import XCTest
@testable import StepJoy

final class RoutePositionCalculatorTests: XCTestCase {

    private func assertCoordinate(
        _ result: (latitude: Double, longitude: Double)?,
        lat: Double,
        lon: Double,
        accuracy: Double = 1e-9,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard let result else {
            XCTFail("期望返回坐标 (\(lat), \(lon))，实际为 nil", file: file, line: line)
            return
        }
        XCTAssertEqual(result.latitude, lat, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(result.longitude, lon, accuracy: accuracy, file: file, line: line)
    }

    // MARK: - 直线三段（里程 [0, 1000, 2000]，坐标 (0,0)→(1,1)→(2,2)）

    private let coords: [(latitude: Double?, longitude: Double?)] = [(0, 0), (1, 1), (2, 2)]
    private let distances = [0.0, 1000, 2000]

    func testStartPoint() {
        assertCoordinate(
            RoutePositionCalculator.position(coordinates: coords, nodeDistances: distances, distance: 0),
            lat: 0, lon: 0
        )
    }

    func testMidSegment() {
        assertCoordinate(
            RoutePositionCalculator.position(coordinates: coords, nodeDistances: distances, distance: 500),
            lat: 0.5, lon: 0.5
        )
    }

    func testExactlyOnNode() {
        assertCoordinate(
            RoutePositionCalculator.position(coordinates: coords, nodeDistances: distances, distance: 1000),
            lat: 1, lon: 1
        )
    }

    func testSecondSegment() {
        assertCoordinate(
            RoutePositionCalculator.position(coordinates: coords, nodeDistances: distances, distance: 1500),
            lat: 1.5, lon: 1.5
        )
    }

    func testFinishPoint() {
        assertCoordinate(
            RoutePositionCalculator.position(coordinates: coords, nodeDistances: distances, distance: 2000),
            lat: 2, lon: 2
        )
    }

    func testClampsAboveTotal() {
        assertCoordinate(
            RoutePositionCalculator.position(coordinates: coords, nodeDistances: distances, distance: 9999),
            lat: 2, lon: 2
        )
    }

    func testClampsBelowZero() {
        assertCoordinate(
            RoutePositionCalculator.position(coordinates: coords, nodeDistances: distances, distance: -5),
            lat: 0, lon: 0
        )
    }

    // MARK: - 边界与降级

    func testSingleNodeAlwaysReturnsItself() {
        let one: [(latitude: Double?, longitude: Double?)] = [(30.5, 114.2)]
        assertCoordinate(
            RoutePositionCalculator.position(coordinates: one, nodeDistances: [0], distance: 0),
            lat: 30.5, lon: 114.2
        )
        assertCoordinate(
            RoutePositionCalculator.position(coordinates: one, nodeDistances: [0], distance: 100),
            lat: 30.5, lon: 114.2
        )
    }

    func testMissingCoordinateReturnsNil() {
        let coordsWithNil: [(latitude: Double?, longitude: Double?)] = [(0, 0), (nil, 1), (2, 2)]
        XCTAssertNil(RoutePositionCalculator.position(coordinates: coordsWithNil, nodeDistances: distances, distance: 1500))
    }

    func testEmptyInputsReturnNil() {
        XCTAssertNil(RoutePositionCalculator.position(coordinates: [], nodeDistances: [], distance: 0))
    }

    func testMismatchedCountsReturnNil() {
        XCTAssertNil(RoutePositionCalculator.position(coordinates: coords, nodeDistances: [0, 1000], distance: 500))
    }

    func testZeroTotalDistanceReturnsNil() {
        let zero: [(latitude: Double?, longitude: Double?)] = [(0, 0), (1, 1)]
        XCTAssertNil(RoutePositionCalculator.position(coordinates: zero, nodeDistances: [0, 0], distance: 0))
    }

    // MARK: - 环线：起终同名节点闭合，末点回到终点坐标

    func testClosedLoopFinishReturnsLastNode() {
        let loop: [(latitude: Double?, longitude: Double?)] = [(29.605, 119.045), (29.590, 119.060), (29.605, 119.045)]
        let loopDistances = [0.0, 1000, 2000]
        assertCoordinate(
            RoutePositionCalculator.position(coordinates: loop, nodeDistances: loopDistances, distance: 2000),
            lat: 29.605, lon: 119.045
        )
        // 环线中途（第一个节点处）
        assertCoordinate(
            RoutePositionCalculator.position(coordinates: loop, nodeDistances: loopDistances, distance: 1000),
            lat: 29.590, lon: 119.060
        )
    }
}
