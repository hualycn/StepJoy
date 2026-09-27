//
//  FormattersTests.swift
//  StepJoyTests
//
//  职责：锁定共享格式化口径。App 与桌面组件共用 StepJoyWidgetShared/Formatters，
//       因此这里同时是"两端口径一致"的守门测试。
//  依赖：Formatters。
//  被谁使用：单元测试。
//

import XCTest
@testable import StepJoy

final class FormattersTests: XCTestCase {

    /// 线路进度用一位小数：长线路上走几公里也能看到 0.1% 量级的变化，
    /// 取整会让用户长时间看到"0%"而以为进度没动。
    func testPercentTextKeepsOneDecimal() {
        XCTAssertEqual(Formatters.percentText(0), "0.0")
        XCTAssertEqual(Formatters.percentText(0.04), "0.0")
        XCTAssertEqual(Formatters.percentText(12.34), "12.3")
        XCTAssertEqual(Formatters.percentText(99.96), "100.0", "四舍五入到一位小数")
        XCTAssertEqual(Formatters.percentText(100), "100.0")
    }

    func testPercentTextSupportsCustomDecimals() {
        XCTAssertEqual(Formatters.percentText(12.34, decimals: 0), "12")
        XCTAssertEqual(Formatters.percentText(12.346, decimals: 2), "12.35")
    }

    /// 达成率仍用整数百分比（组件文案依赖它）：今日目标达成 124% 不写成 124.0%。
    func testIntegerPercentStaysForGoalAchievement() {
        XCTAssertEqual(Formatters.percent(124.4), 124)
        XCTAssertEqual(Formatters.percent(99.6), 100)
    }
}
