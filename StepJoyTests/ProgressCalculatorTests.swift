//
//  ProgressCalculatorTests.swift
//  StepJoyTests
//
//  职责：覆盖进度计算器的边界场景（起跑/中间/落点/超终点）。
//  依赖：ProgressCalculator。
//  被谁使用：单元测试。
//

import XCTest
@testable import StepJoy

@MainActor
final class ProgressCalculatorTests: XCTestCase {

    private let calculator = ProgressCalculator()
    private let nodes: [Double] = [0, 12000, 28000, 45000, 60000]

    func testStartPoint() {
        let result = calculator.calculate(distance: 0, nodeDistances: nodes)
        XCTAssertEqual(result.overallPercent, 0, accuracy: 0.001)
        XCTAssertEqual(result.prevIndex, 0)
        XCTAssertEqual(result.nextIndex, 1)
        XCTAssertEqual(result.segmentPercent, 0, accuracy: 0.001)
        XCTAssertEqual(result.remaining, 12000, accuracy: 0.001)
    }

    func testMiddleSegment() {
        let result = calculator.calculate(distance: 20000, nodeDistances: nodes)
        XCTAssertEqual(result.prevIndex, 1)
        XCTAssertEqual(result.nextIndex, 2)
        XCTAssertEqual(result.segmentPercent, 50, accuracy: 0.001)
        XCTAssertEqual(result.remaining, 8000, accuracy: 0.001)
    }

    func testExactlyOnNode() {
        let result = calculator.calculate(distance: 12000, nodeDistances: nodes)
        XCTAssertEqual(result.prevIndex, 1)
        XCTAssertEqual(result.nextIndex, 2)
        XCTAssertEqual(result.segmentPercent, 0, accuracy: 0.001)
        XCTAssertEqual(result.remaining, 16000, accuracy: 0.001)
    }

    func testBeyondFinish() {
        let result = calculator.calculate(distance: 90000, nodeDistances: nodes)
        XCTAssertEqual(result.overallPercent, 100, accuracy: 0.001)
        XCTAssertNil(result.nextIndex)
        XCTAssertEqual(result.prevIndex, 4)
        XCTAssertEqual(result.segmentPercent, 100, accuracy: 0.001)
        XCTAssertEqual(result.remaining, 0, accuracy: 0.001)
    }

    func testEmptyDistances() {
        let result = calculator.calculate(distance: 100, nodeDistances: [])
        XCTAssertEqual(result, .zero)
    }
}