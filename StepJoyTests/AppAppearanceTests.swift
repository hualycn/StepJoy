//
//  AppAppearanceTests.swift
//  StepJoyTests
//
//  职责：锁定外观主题的持久化原始值与到 ColorScheme 的映射。
//       rawValue 是写进 UserDefaults 的持久化字段，改名会让已有用户的选择失效。
//  依赖：AppAppearance。
//

import SwiftUI
import XCTest
@testable import StepJoy

@MainActor
final class AppAppearanceTests: XCTestCase {

    func testRawValuesAreStable() {
        XCTAssertEqual(AppAppearance.system.rawValue, "system")
        XCTAssertEqual(AppAppearance.light.rawValue, "light")
        XCTAssertEqual(AppAppearance.dark.rawValue, "dark")
        XCTAssertEqual(AppAppearance.defaultValue, AppAppearance.system.rawValue)
    }

    func testColorSchemeMapping() {
        XCTAssertNil(AppAppearance.system.colorScheme, "跟随系统要传 nil")
        XCTAssertEqual(AppAppearance.light.colorScheme, .light)
        XCTAssertEqual(AppAppearance.dark.colorScheme, .dark)
    }

    /// 存入非法值（历史脏数据）时，读取侧应当落到"跟随系统"。
    func testUnknownStoredValueFallsBackToSystem() {
        XCTAssertNil(AppAppearance(rawValue: "midnight")?.colorScheme)
    }
}
