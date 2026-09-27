//
//  DailyQuoteTests.swift
//  StepJoyTests
//
//  职责：验证首页励志语录的内容约束与每日选取逻辑。
//
//  为什么长这样的测试：首页标题是 20pt 粗体、右侧还要留 40pt 菜单按钮，
//  句子一长就会折行、挤压版式，所以"单条字数上限"写成了测试而不是注释；
//  而"同一天不跳字"是随机语录最容易踩的坑（标题会随步数同步频繁重算）。
//  依赖：DailyQuote。
//  被谁使用：单元测试。
//

import XCTest
@testable import StepJoy

final class DailyQuoteTests: XCTestCase {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return calendar
    }

    /// 每个用例一份独立的偏好存储，避免污染真实设置、也避免用例之间互相影响。
    private func makeStore() -> UserDefaults {
        let suite = "DailyQuoteTests.\(UUID().uuidString)"
        let store = UserDefaults(suiteName: suite)!
        store.removePersistentDomain(forName: suite)
        return store
    }

    private func day(_ offset: Int, hour: Int = 9) -> Date {
        let base = calendar.date(from: DateComponents(year: 2026, month: 9, day: 27, hour: hour)) ?? .now
        return calendar.date(byAdding: .day, value: offset, to: base) ?? base
    }

    // MARK: - 语料本身（版式约束）

    /// 语录库：非空、不重复、无首尾空白，且单条长度不超过版式上限。
    func testQuoteLibraryFitsHeadlineLayout() {
        XCTAssertFalse(DailyQuote.all.isEmpty)
        XCTAssertEqual(Set(DailyQuote.all).count, DailyQuote.all.count, "语录不应重复")

        for quote in DailyQuote.all {
            XCTAssertEqual(quote, quote.trimmingCharacters(in: .whitespacesAndNewlines), "不应带首尾空白：\(quote)")
            XCTAssertGreaterThanOrEqual(quote.count, 4, "过短的语录没有信息量：\(quote)")
            XCTAssertLessThanOrEqual(
                quote.count,
                DailyQuote.maxLength,
                "语录过长会挤压首页标题版式（上限 \(DailyQuote.maxLength) 字）：\(quote)"
            )
        }
    }

    /// 最长的一条也必须落在"两行以内"的预算里：一行约 15 字，两行 30 字。
    func testLongestQuoteStillFitsTwoLines() {
        let longest = DailyQuote.all.map(\.count).max() ?? 0
        XCTAssertLessThanOrEqual(longest, DailyQuote.maxLength)
        XCTAssertLessThanOrEqual(longest, 30, "超过两行的语录不适合放在首页标题位置")
    }

    // MARK: - 每日选取

    /// 同一天内（不同时刻、多次调用）必须始终是同一句：标题会随同步频繁重算，不能跳字。
    func testQuoteIsStableWithinTheSameDay() {
        let store = makeStore()
        let morning = day(0, hour: 7)
        let night = day(0, hour: 23)

        let first = DailyQuote.quote(for: morning, store: store, calendar: calendar) { _ in 3 }
        let second = DailyQuote.quote(for: night, store: store, calendar: calendar) { _ in 11 }

        XCTAssertEqual(first, second, "同一天内不应换句，哪怕重新走一次随机")
        XCTAssertEqual(first, DailyQuote.all[3])
    }

    /// 跨天会换成新的一句，且不会与前一天重复。
    func testQuoteChangesNextDayWithoutRepeating() {
        let store = makeStore()
        let first = DailyQuote.quote(for: day(0), store: store, calendar: calendar) { _ in 5 }
        let second = DailyQuote.quote(for: day(1), store: store, calendar: calendar) { _ in 5 }

        XCTAssertEqual(first, DailyQuote.all[5])
        XCTAssertEqual(second, DailyQuote.all[6], "随到与上一条相同的下标时应顺延，避免连续两天重复")
        XCTAssertNotEqual(first, second)
    }

    /// 随机下标越界（实现异常时）也不能取到库外内容。
    func testQuoteClampsRandomIndex() {
        let store = makeStore()
        let quote = DailyQuote.quote(for: day(0), store: store, calendar: calendar) { _ in 999 }
        XCTAssertEqual(quote, DailyQuote.all[DailyQuote.all.count - 1])
    }

    /// 任何一天、任何取值都只能来自语录库，且不为空。
    func testQuoteAlwaysComesFromLibrary() {
        let store = makeStore()
        let library = Set(DailyQuote.all)
        for offset in [-400, -1, 0, 1, 365] {
            let quote = DailyQuote.quote(for: day(offset), store: store, calendar: calendar) { count in
                count - 1
            }
            XCTAssertFalse(quote.isEmpty)
            XCTAssertTrue(library.contains(quote), "取到库外语录：\(quote)")
        }
    }
}
