//
//  CompanionGapTests.swift
//  StepJoyTests
//
//  职责：验证"用户与伙伴差距"的唯一口径——并驾齐驱阈值、谁在前、文案。
//       这套口径此前散落在 5 处，改一处忘其他就会让首页与伙伴页互相打脸。
//  依赖：CompanionGap、Formatters。
//

import XCTest
@testable import StepJoy

/// 标注 @MainActor：App target 默认按 MainActor 隔离，CompanionGap.Side 的 Equatable 合成实现
/// 也是 MainActor 隔离的，在非隔离上下文里比较会报警告（Swift 6 直接报错）。
@MainActor
final class CompanionGapTests: XCTestCase {

    /// 差距小于阈值 → 并驾齐驱。
    func testTiedWithinThreshold() {
        let state = CompanionGap.state(userDistance: 1_000, companionDistance: 1_049)
        XCTAssertEqual(state.side, .tied)
        XCTAssertTrue(state.isCloseRace)
        XCTAssertFalse(state.isUserAhead)
    }

    /// 正好等于阈值时已经不算并驾齐驱（判定条件是"小于"）。
    func testBoundaryAtThresholdIsNotTied() {
        let state = CompanionGap.state(
            userDistance: 1_000 + CompanionGap.closeRaceThreshold,
            companionDistance: 1_000
        )
        XCTAssertEqual(state.side, .user)
        XCTAssertEqual(state.distance, CompanionGap.closeRaceThreshold, accuracy: 0.001)
    }

    /// 伙伴领先：带符号差距为负，文案是"落后"。
    func testCompanionAhead() {
        let state = CompanionGap.state(userDistance: 1_000, companionDistance: 2_000)
        XCTAssertEqual(state.side, .companion)
        XCTAssertEqual(state.signedGap, -1_000, accuracy: 0.001)
        XCTAssertEqual(CompanionGap.text(state), "落后 1.0 km")
    }

    /// 用户领先：短文案用"领先"，完整文案带上"你"。
    func testUserAheadText() {
        let state = CompanionGap.state(userDistance: 3_200, companionDistance: 2_000)
        XCTAssertEqual(CompanionGap.text(state), "领先 1.2 km")
        XCTAssertEqual(CompanionGap.fullText(state, companionName: "阿步"), "你领先 1.2 km")
    }
}
