//
//  WidgetFormatTests.swift
//  StepJoyTests
//
//  职责：锁定组件里的「同步时间」文案：分档口径，以及**宽度预算**。
//  依赖：WidgetFormat、WidgetFont。
//  被谁使用：单元测试。
//
//  为什么要写宽度断言：组件头部只有一格，小尺寸内部宽度约 126pt，标题就占掉约 48pt。
//  之前这里用的是 `date.formatted(.dateTime.hour().minute())`，12 小时制地域会写成
//  "9月27日 晚上10:30"（实测 142pt），直接把标题挤掉；跨天时又会漏出"昨天 22:30"，
//  看起来像"组件显示的是昨天的数据"。文案口径和长度都必须被测试钉住。
//

import XCTest
import UIKit
@testable import StepJoy

@MainActor
final class WidgetFormatTests: XCTestCase {

    /// 小尺寸组件（systemSmall 158pt）扣除默认内容边距后的可用宽度。
    private let smallWidgetInnerWidth: CGFloat = 126
    /// 中尺寸组件（systemMedium 338pt）扣除默认内容边距后的可用宽度。
    private let mediumWidgetInnerWidth: CGFloat = 306

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return calendar
    }

    private let chinese = Locale(identifier: "zh_CN")

    private func date(day: Int = 27, hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute)) ?? .now
    }

    private func width(_ text: String, size: CGFloat, weight: UIFont.Weight = .regular) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: weight)]).width
    }

    // MARK: - 文案分档

    /// 头部短标记：今天只给时钟、昨天带"昨天"、更早只给日期（不再带时刻，日期是长度上限）。
    func testLastSyncShortTextStaysShort() {
        let now = date(day: 28, hour: 9)

        XCTAssertEqual(
            WidgetFormat.lastSyncShortText(date(day: 28, hour: 7, minute: 5), now: now, calendar: calendar, locale: chinese),
            "07:05"
        )
        XCTAssertEqual(
            WidgetFormat.lastSyncShortText(date(day: 27, hour: 22, minute: 30), now: now, calendar: calendar, locale: chinese),
            "昨天 22:30"
        )
        XCTAssertEqual(
            WidgetFormat.lastSyncShortText(date(day: 25, hour: 22, minute: 30), now: now, calendar: calendar, locale: chinese),
            "9月25日"
        )
    }

    /// 正文完整说法：明确写出"上次同步"，今天同步过但没读到数据时也要说清是哪天的几点。
    func testLastSyncTextSpellsOutLastSync() {
        let now = date(day: 28, hour: 9)

        XCTAssertEqual(
            WidgetFormat.lastSyncText(date(day: 28, hour: 7, minute: 5), now: now, calendar: calendar, locale: chinese),
            "上次同步 今天 07:05"
        )
        XCTAssertEqual(
            WidgetFormat.lastSyncText(date(day: 27, hour: 22, minute: 30), now: now, calendar: calendar, locale: chinese),
            "上次同步 昨天 22:30"
        )
        XCTAssertEqual(
            WidgetFormat.lastSyncText(date(day: 25, hour: 22, minute: 30), now: now, calendar: calendar, locale: chinese),
            "上次同步 9月25日"
        )
    }

    /// 时钟固定 24 小时制：12 小时制地域下不能出现 "晚上10:30"（太长）或 "10:30"（把 22:30 说成 10:30）。
    func testClockTextIsAlwaysTwentyFourHour() {
        let now = date(day: 27, hour: 23, minute: 59)
        let english = Locale(identifier: "en_US")

        XCTAssertEqual(
            WidgetFormat.lastSyncShortText(date(hour: 22, minute: 30), now: now, calendar: calendar, locale: english),
            "22:30"
        )
    }

    // MARK: - 宽度预算

    /// 头部一行 = 标题 + 间距 + 短标记，必须落在小尺寸可用宽度内。
    func testSmallHeaderFitsWidthBudget() {
        let title = "今日步数"
        let titleWidth = width(title, size: WidgetFont.body, weight: .semibold)
        let now = date(day: 28, hour: 9)
        let generatedAtCases = [
            date(day: 28, hour: 7, minute: 5),
            date(day: 27, hour: 22, minute: 30),
            date(day: 25, hour: 22, minute: 30),
        ]

        for generatedAt in generatedAtCases {
            let trailing = WidgetFormat.lastSyncShortText(generatedAt, now: now, calendar: calendar, locale: chinese)
            let total = titleWidth + 4 /* HStack spacing */ + 4 /* Spacer 最小宽度 */ + width(trailing, size: WidgetFont.caption)
            XCTAssertLessThanOrEqual(
                total, smallWidgetInnerWidth,
                "小尺寸头部「\(title) + \(trailing)」宽 \(total)pt，超出可用 \(smallWidgetInnerWidth)pt"
            )
        }
    }

    /// 中尺寸头部同样要放得下（标题里有目标步数，本身就更长）。
    func testMediumHeaderFitsWidthBudget() {
        let title = "今日步数 · 目标 6,000"
        let titleWidth = width(title, size: WidgetFont.body, weight: .semibold)
        let now = date(day: 28, hour: 9)
        let generatedAtCases = [
            date(day: 28, hour: 7, minute: 5),
            date(day: 27, hour: 22, minute: 30),
            date(day: 25, hour: 22, minute: 30),
        ]

        for generatedAt in generatedAtCases {
            let trailing = WidgetFormat.lastSyncShortText(generatedAt, now: now, calendar: calendar, locale: chinese)
            let total = titleWidth + 4 + 4 + width(trailing, size: WidgetFont.caption)
            XCTAssertLessThanOrEqual(
                total, mediumWidgetInnerWidth,
                "中尺寸头部「\(title) + \(trailing)」宽 \(total)pt，超出可用 \(mediumWidgetInnerWidth)pt"
            )
        }
    }

    /// 小尺寸底部那一行（"上次同步 …"，footnote 11pt semibold）也要放得下。
    func testSmallFooterFitsWidthBudget() {
        let now = date(day: 28, hour: 9)
        let generatedAtCases = [
            date(day: 28, hour: 7, minute: 5),
            date(day: 27, hour: 22, minute: 30),
            date(day: 25, hour: 22, minute: 30),
        ]

        for generatedAt in generatedAtCases {
            let text = WidgetFormat.lastSyncText(generatedAt, now: now, calendar: calendar, locale: chinese)
            let textWidth = width(text, size: WidgetFont.footnote, weight: .semibold)
            XCTAssertLessThanOrEqual(
                textWidth, smallWidgetInnerWidth,
                "小尺寸底部「\(text)」宽 \(textWidth)pt，超出可用 \(smallWidgetInnerWidth)pt"
            )
        }
    }
}
