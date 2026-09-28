//
//  CompanionDialogueEngineTests.swift
//  StepJoyTests
//
//  职责：锁定伙伴话术口径——场景判定、当天稳定挑选、以及首页「点气泡换一句」依赖的候选与偏移回绕。
//  依赖：CompanionDialogueEngine、Companion、CompanionGap。
//  被谁使用：单元测试。
//

import XCTest
@testable import StepJoy

final class CompanionDialogueEngineTests: XCTestCase {

    private func makeCompanion(_ personality: CompanionPersonality) -> Companion {
        Companion(
            name: "阿步",
            type: .fox,
            personality: personality,
            mode: .fixed,
            dailySteps: 6000
        )
    }

    /// 同场景要有足够候选，否则"点一下换一句"点了没反应。
    func testSceneHasMultipleDistinctLines() {
        let engine = CompanionDialogueEngine()
        for personality in CompanionPersonality.allCases {
            let lines = engine.dialogueLines(for: .closeRace, companion: makeCompanion(personality))
            XCTAssertGreaterThan(lines.count, 1, "并驾齐驱场景应有多句候选：\(personality.rawValue)")
            XCTAssertEqual(Set(lines).count, lines.count, "候选里不应有重复句：\(personality.rawValue)")
        }
    }

    /// 偏移量按候选数回绕：偏移一圈回到原句，负偏移同样安全。
    func testVariantOffsetWrapsAround() {
        let engine = CompanionDialogueEngine()
        let target = makeCompanion(.energetic)
        let count = engine.dialogueLines(for: .companionAhead, companion: target).count
        let base = engine.dialogue(for: .companionAhead, companion: target)

        XCTAssertEqual(
            engine.dialogue(for: .companionAhead, companion: target, variantOffset: count),
            base,
            "偏移一圈应回到当天挑中的那句"
        )
        XCTAssertEqual(
            engine.dialogue(for: .companionAhead, companion: target, variantOffset: -count),
            base,
            "负偏移也要能回绕"
        )
        XCTAssertNotEqual(
            engine.dialogue(for: .companionAhead, companion: target, variantOffset: 1),
            base,
            "换一句必须换到不同的句子"
        )
    }

    /// 连续点击应能把该场景的候选走一遍，不重复、不遗漏。
    func testCyclingCoversEveryLineInScene() {
        let engine = CompanionDialogueEngine()
        let target = makeCompanion(.gentle)
        let lines = engine.dialogueLines(for: .userAhead, companion: target)
        let picked = Set((0..<lines.count).map { offset in
            engine.dialogue(for: .userAhead, companion: target, variantOffset: offset)
        })
        XCTAssertEqual(picked.count, lines.count, "每个偏移应命中不同的候选")
    }

    /// 场景判定：领先 / 落后 / 并驾齐驱 / 刚超越分别落到对应场景。
    func testSceneForPosition() {
        let engine = CompanionDialogueEngine()
        XCTAssertEqual(engine.sceneForPosition(userDistance: 1_000, companionDistance: 1_000), .closeRace)
        XCTAssertEqual(engine.sceneForPosition(userDistance: 2_000, companionDistance: 1_000), .userAhead)
        XCTAssertEqual(engine.sceneForPosition(userDistance: 1_000, companionDistance: 2_000), .companionAhead)
        XCTAssertEqual(
            engine.sceneForPosition(userDistance: 2_000, companionDistance: 1_000, isNewOvertake: true),
            .userOvertakes
        )
        XCTAssertEqual(
            engine.sceneForPosition(userDistance: 1_000, companionDistance: 2_000, isNewOvertake: true),
            .companionOvertakes
        )
    }

    /// {node} 占位必须代入实际站名，不能把花括号原样念给用户。
    func testNodePlaceholderIsReplaced() {
        let engine = CompanionDialogueEngine()
        let lines = engine.dialogueLines(for: .reachNode, companion: makeCompanion(.gentle), nodeName: "樱花亭")
        XCTAssertFalse(lines.isEmpty)
        for line in lines {
            XCTAssertFalse(line.contains("{node}"), "不能把占位符原样展示：\(line)")
        }
        XCTAssertTrue(lines.contains { $0.contains("樱花亭") }, "应有候选代入了站名")
    }

    /// 桌面组件等只取默认那句（offset 0）的调用方不受换句功能影响。
    func testPositionDialogueMatchesDefaultPick() {
        let engine = CompanionDialogueEngine()
        let target = makeCompanion(.energetic)
        XCTAssertEqual(
            engine.dialogueForPosition(userDistance: 1_000, companionDistance: 2_000, companion: target),
            engine.dialogue(for: .companionAhead, companion: target)
        )
    }
}
