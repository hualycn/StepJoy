//
//  CompletionEstimatorTests.swift
//  StepJoyTests
//
//  职责：锁定线路页「预计完成」的展示口径（剩余距离 ÷ 近 7 天日均，向上取整）与各降级文案。
//  依赖：CompletionEstimator。
//  被谁使用：单元测试。
//

import XCTest
@testable import StepJoy

final class CompletionEstimatorTests: XCTestCase {

    func testCompletedWhenNoRemainingDistance() {
        XCTAssertEqual(
            CompletionEstimator.text(remainingDistance: 0, averageDailyDistance: 8_000),
            "已完成"
        )
        XCTAssertEqual(
            CompletionEstimator.text(remainingDistance: -1_200, averageDailyDistance: 8_000),
            "已完成"
        )
    }

    func testInsufficientDataWhenAverageIsZero() {
        XCTAssertEqual(
            CompletionEstimator.text(remainingDistance: 5_000, averageDailyDistance: 0),
            "积累中"
        )
    }

    func testRoundsUpToWholeDays() {
        // 185 km ÷ 4.7 km/天 = 39.36 → 40 天（与首页「日均」为同一口径）
        XCTAssertEqual(
            CompletionEstimator.text(remainingDistance: 185_000, averageDailyDistance: 4_700),
            "40天"
        )
    }

    func testNeverShowsZeroDays() {
        XCTAssertEqual(
            CompletionEstimator.text(remainingDistance: 10, averageDailyDistance: 8_000),
            "1天"
        )
    }

    func testExactlyOneYearIsStillShownInDays() {
        XCTAssertEqual(
            CompletionEstimator.text(remainingDistance: 3_650_000, averageDailyDistance: 10_000),
            "365天"
        )
    }

    func testOverOneYearCollapsesToLabel() {
        // 2060 km ÷ 5 km/天 = 412 天 > 365
        XCTAssertEqual(
            CompletionEstimator.text(remainingDistance: 2_060_000, averageDailyDistance: 5_000),
            "一年+"
        )
    }
}
