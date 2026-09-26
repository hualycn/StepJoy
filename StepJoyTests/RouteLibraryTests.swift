//
//  RouteLibraryTests.swift
//  StepJoyTests
//
//  职责：验证线路库分组：章节聚合到父线路条目下、按章序排列、与父线路同区展示，
//       父线路缺失时章节仍能作为独立条目被选中。
//  依赖：RouteLibrary、Route（RouteChapterInfo）。
//  被谁使用：单元测试。
//

import XCTest
@testable import StepJoy

final class RouteLibraryTests: XCTestCase {

    private func makeRoute(
        name: String,
        kilometers: Double,
        difficulty: RouteDifficulty,
        chapter: RouteChapterInfo? = nil
    ) -> Route {
        Route(
            name: name,
            totalDistance: kilometers * 1000,
            difficulty: difficulty,
            chapterInfo: chapter
        )
    }

    /// 章节不再各占一行，而是聚合到父线路条目下并按章序排列。
    func testChaptersAggregateUnderParentInOrder() {
        let parent = makeRoute(name: "318川藏线", kilometers: 2140, difficulty: .hard)
        let chapter1 = makeRoute(
            name: "318川藏线·第1/3章 成都→康定",
            kilometers: 309,
            difficulty: .moderate,
            chapter: RouteChapterInfo(parentName: "318川藏线", index: 1, count: 3)
        )
        let chapter2 = makeRoute(
            name: "318川藏线·第2/3章 康定→理塘",
            kilometers: 219,
            difficulty: .moderate,
            chapter: RouteChapterInfo(parentName: "318川藏线", index: 2, count: 3)
        )
        let chapter3 = makeRoute(
            name: "318川藏线·第3/3章 理塘→拉萨",
            kilometers: 1612,
            difficulty: .moderate,
            chapter: RouteChapterInfo(parentName: "318川藏线", index: 3, count: 3)
        )
        let easyRoute = makeRoute(name: "徽杭古道", kilometers: 20, difficulty: .easy)

        // 输入顺序故意打乱，分组结果必须与输入顺序无关。
        let library = RouteLibrary(routes: [chapter2, parent, easyRoute, chapter3, chapter1])

        XCTAssertEqual(library.sections.count, 2)

        let hardSection = library.sections.first { $0.difficulty == .hard }
        XCTAssertEqual(hardSection?.items.count, 1, "章节不应各自成为条目")
        XCTAssertEqual(hardSection?.items.first?.route.name, "318川藏线")
        XCTAssertEqual(hardSection?.items.first?.chapters.map(\.chapterIndex), [1, 2, 3])
        XCTAssertTrue(hardSection?.containsSeries == true)

        // 章节自身难度是"适中"，但要跟着父线路走，不能单独出现在适中分区里。
        XCTAssertNil(library.sections.first { $0.difficulty == .moderate })
    }

    /// 章节短标题取线路名后半段；不符合命名约定时回退为完整线路名。
    func testChapterTitleFallsBackToFullName() {
        let chapter = makeRoute(
            name: "318川藏线·第2/7章 康定→理塘",
            kilometers: 219,
            difficulty: .moderate,
            chapter: RouteChapterInfo(parentName: "318川藏线", index: 2, count: 7)
        )
        XCTAssertEqual(chapter.chapterTitle, "康定→理塘")

        let custom = makeRoute(
            name: "非约定命名",
            kilometers: 100,
            difficulty: .moderate,
            chapter: RouteChapterInfo(parentName: "某线路", index: 1, count: 2)
        )
        XCTAssertEqual(custom.chapterTitle, "非约定命名")
    }

    /// 普通线路没有章节归属信息，也不会被当作章节。
    func testPlainRouteHasNoChapterInfo() {
        let route = makeRoute(name: "徽杭古道", kilometers: 20, difficulty: .easy)
        XCTAssertNil(route.chapterInfo)
        XCTAssertEqual(route.chapterTitle, "徽杭古道")
    }

    /// 兜底：父线路缺失时（历史数据异常），章节仍作为独立条目出现在列表里，不会"消失"。
    func testOrphanChapterStaysSelectable() {
        let orphan = makeRoute(
            name: "缺失线路·第1/2章 起点→中点",
            kilometers: 120,
            difficulty: .moderate,
            chapter: RouteChapterInfo(parentName: "缺失线路", index: 1, count: 2)
        )

        let library = RouteLibrary(routes: [orphan])

        XCTAssertEqual(library.sections.count, 1)
        XCTAssertEqual(library.sections.first?.items.count, 1)
        XCTAssertEqual(library.sections.first?.items.first?.route.name, orphan.name)
        XCTAssertFalse(library.sections.first?.items.first?.isSeries == true)
    }
}
