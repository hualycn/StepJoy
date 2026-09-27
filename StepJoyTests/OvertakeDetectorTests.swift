//
//  OvertakeDetectorTests.swift
//  StepJoyTests
//
//  职责：验证超越判定的三件事——首次只建立基准、并驾齐驱阈值内不判定、领先者翻转才算超越。
//  依赖：OvertakeDetector、OvertakeEvent、Companion、Route。
//

import XCTest
@testable import StepJoy

final class OvertakeDetectorTests: XCTestCase {

    private let detector = OvertakeDetector()

    /// 首次判定（没有历史领先者）不报"新超越"，但会把当前领先者放在 type 里返回，
    /// 由调用方（CompanionProgressService）落库为基准——基准不落库会导致超越功能整体失效。
    func testFirstEvaluationDoesNotCreateEvent() {
        let result = detector.detect(
            userDistance: 5_000,
            companionDistance: 1_000,
            lastKnownLeader: nil
        )
        XCTAssertFalse(result.isNewOvertake)
        XCTAssertEqual(result.type, .userOvertakes)
    }

    /// 差距在"并驾齐驱"阈值内（< 50 m）不算超越，避免贴在一起时来回翻转。
    func testWithinDebounceIsNotOvertake() {
        let result = detector.detect(
            userDistance: 1_020,
            companionDistance: 1_000,
            lastKnownLeader: .companionOvertakes
        )
        XCTAssertFalse(result.isNewOvertake)
        XCTAssertNil(result.type)
    }

    /// 领先者从"伙伴"翻转成"用户" → 记为一次新超越。
    func testLeaderFlipCreatesOvertake() {
        let result = detector.detect(
            userDistance: 2_000,
            companionDistance: 1_000,
            lastKnownLeader: .companionOvertakes
        )
        XCTAssertTrue(result.isNewOvertake)
        XCTAssertEqual(result.type, .userOvertakes)
    }

    /// 领先者没变时不算新的超越。
    func testSameLeaderIsNotNewOvertake() {
        let result = detector.detect(
            userDistance: 2_000,
            companionDistance: 1_000,
            lastKnownLeader: .userOvertakes
        )
        XCTAssertFalse(result.isNewOvertake)
    }

}
