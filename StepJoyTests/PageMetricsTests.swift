import XCTest

@testable import StepJoy

final class PageMetricsTests: XCTestCase {
    func testOnlySplitWhenBothColumnsAreReadable() {
        func page(_ width: CGFloat, regular: Bool = true, accessibility: Bool = false) -> PageMetrics {
            PageMetrics(size: CGSize(width: width, height: 600), regular: regular, accessibility: accessibility)
        }
        XCTAssertFalse(page(645).isSplit)
        XCTAssertEqual(page(646).contentWidth, 300)
        XCTAssertTrue(page(669).isSplit)
        XCTAssertFalse(page(900, regular: false).isSplit)
        XCTAssertFalse(page(900, accessibility: true).isSplit)
        XCTAssertEqual(page(0).contentWidth, 0)
    }

    func testBookAndTabletopUseLocalDivisionWithMargins() throws {
        let size = CGSize(width: 890, height: 620)
        let book = CGRect(x: 400, y: -80, width: 46, height: 780)
        let table = CGRect(x: -20, y: 240, width: 930, height: 48)
        for fold in [book, table] {
            let page = PageMetrics(size: size, regular: true, accessibility: false, division: fold)
            let other = try XCTUnwrap(page.secondary)
            XCTAssertTrue(page.primary.intersection(fold).isEmpty)
            XCTAssertTrue(other.intersection(fold).isEmpty)
            XCTAssertTrue(page.primary.intersection(other).isEmpty)
            if fold == book {
                XCTAssertEqual(page.primary.maxX, book.minX - 16)
                XCTAssertEqual(other.minX, book.maxX + 16)
            } else {
                XCTAssertEqual(page.primary.maxY, table.minY)
                XCTAssertEqual(other.minY, table.maxY)
            }
        }
    }

    func testNarrowPaneAndAccessibilityUseTheLargerSide() {
        let size = CGSize(width: 900, height: 620)
        let narrow = CGRect(x: 268, y: 0, width: 40, height: 620)
        let page = PageMetrics(size: size, regular: true, accessibility: false, division: narrow)
        XCTAssertFalse(page.isSplit)
        XCTAssertGreaterThan(page.primary.minX, narrow.maxX)
        let fold = CGRect(x: 0, y: 330, width: 900, height: 50)
        let stacked = PageMetrics(size: size, regular: true, accessibility: true, division: fold)
        XCTAssertEqual(stacked.primary.maxY, fold.minY)
        XCTAssertEqual(stacked.secondary?.minY, fold.maxY)
        let book = CGRect(x: 460, y: 0, width: 40, height: 620)
        let large = PageMetrics(size: size, regular: true, accessibility: true, division: book)
        XCTAssertFalse(large.isSplit)
        XCTAssertLessThan(large.primary.maxX, book.minX)
        XCTAssertTrue(PageMetrics(size: size, regular: true, accessibility: false,
                                  division: fold.offsetBy(dx: 0, dy: 400)).isSplit)
    }
}
