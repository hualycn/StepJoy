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

@MainActor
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

    // MARK: - 每日距离基准（引导页 / 线路列表的「约 N 天」）

    func testBasisPrefersSevenDayAverage() {
        let basis = CompletionEstimator.dailyDistanceBasis(averageDailyDistance: 5_200, yesterdaySteps: 9_000)
        XCTAssertEqual(basis.meters, 5_200, accuracy: 0.001)
        XCTAssertEqual(basis.source, .average7Days)
        XCTAssertFalse(basis.isFallback)
    }

    func testBasisFallsBackToYesterdaySteps() {
        let basis = CompletionEstimator.dailyDistanceBasis(averageDailyDistance: 0, yesterdaySteps: 6_000)
        // 6,000 步 × 0.7 m/步 = 4,200 m，与伙伴推进用的是同一个每步米数。
        XCTAssertEqual(basis.meters, 4_200, accuracy: 0.001)
        XCTAssertEqual(basis.source, .yesterdaySteps)
    }

    func testBasisUsesSixThousandStepsWhenNoData() {
        let basis = CompletionEstimator.dailyDistanceBasis(averageDailyDistance: 0, yesterdaySteps: nil)
        XCTAssertEqual(basis.meters, 4_200, accuracy: 0.001)
        XCTAssertEqual(basis.source, .fallback)
        XCTAssertTrue(basis.isFallback, "兜底值必须能被界面识别出来，文案要写明按 6,000 步/天估算")
    }

    func testYesterdayZeroStepsFallsBackInsteadOfZeroDistance() {
        // 读到 0 步是有效数据，但不能当成"每天走 0 km"（会算出无穷天数），应走兜底。
        let basis = CompletionEstimator.dailyDistanceBasis(averageDailyDistance: 0, yesterdaySteps: 0)
        XCTAssertEqual(basis.source, .fallback)
    }

    func testCaptionUsesApproximateWording() {
        let basis = CompletionEstimator.dailyDistanceBasis(averageDailyDistance: 4_200, yesterdaySteps: nil)
        // 9.9 km ÷ 4.2 km/天 = 2.36 → 3 天
        XCTAssertEqual(CompletionEstimator.caption(remainingDistance: 9_900, basis: basis), "约 3 天")
        XCTAssertEqual(CompletionEstimator.caption(remainingDistance: 0, basis: basis), "已完成")
        XCTAssertEqual(
            CompletionEstimator.caption(
                remainingDistance: 2_060_000,
                basis: CompletionEstimator.DailyDistanceBasis(meters: 5_000, source: .average7Days)
            ),
            "一年+"
        )
    }

    /// 线路列表里的「约 N 天」与线路页统计卡的「N天」必须同源（只差"约"字），避免两处数字打架。
    func testCaptionAndTextAgreeOnDayCount() {
        let basis = CompletionEstimator.dailyDistanceBasis(averageDailyDistance: 4_700, yesterdaySteps: nil)
        XCTAssertEqual(
            CompletionEstimator.text(remainingDistance: 185_000, averageDailyDistance: basis.meters),
            "40天"
        )
        XCTAssertEqual(CompletionEstimator.caption(remainingDistance: 185_000, basis: basis), "约 40 天")
    }
}
