//
//  RouteLibrary.swift
//  StepJoy
//
//  职责：把线路库整理成可展示的分组结构——按难度分区，长线路的章节聚合到父线路条目下并按章序排列。
//       解决"章节线路各自占一行、和无关线路按里程混排"的乱序问题（选择线路页与引导页共用同一套分组）。
//  依赖：Route、RouteChapterInfo（章节归属字段）。
//  被谁使用：RouteListSheet（线路选择页）、OnboardingFlow（首次引导选择线路）。
//

import Foundation

/// 线路库分组结果：难度分区 → 条目。
struct RouteLibrary {
    /// 一个线路条目：独立线路（chapters 为空），或"长线路 + 它的章节"。
    struct Item: Identifiable {
        /// 条目主线路：独立线路本身，或长线路系列的父线路。
        let route: Route
        /// 该父线路下的章节，已按章序排列；非系列线路为空。
        let chapters: [Route]

        var id: UUID { route.id }
        /// 是否为长线路系列（父线路 + 若干章节）。
        var isSeries: Bool { !chapters.isEmpty }
    }

    /// 按难度分区，分区内条目按里程升序。
    struct Section: Identifiable {
        let difficulty: RouteDifficulty
        let items: [Item]

        var id: RouteDifficulty { difficulty }
        /// 该分区是否含有长线路系列（用于展示"章节可单独选择"的说明）。
        var containsSeries: Bool { items.contains { $0.isSeries } }
    }

    let sections: [Section]

    var isEmpty: Bool { sections.isEmpty }

    /// - Parameter routes: 线路库全量线路（含章节线路）。
    init(routes: [Route]) {
        let chapterRoutes = routes.filter { $0.chapterInfo != nil }
        let standaloneRoutes = routes.filter { $0.chapterInfo == nil }
        let chaptersByParent = Dictionary(grouping: chapterRoutes) { $0.seriesName }
        let parentNames = Set(standaloneRoutes.map(\.name))

        var items: [Item] = standaloneRoutes.map { parent in
            Item(
                route: parent,
                chapters: (chaptersByParent[parent.name] ?? []).sorted { $0.chapterIndex < $1.chapterIndex }
            )
        }
        // 兜底：父线路缺失（历史数据异常）时，章节仍要能被选中，因此作为独立条目展示。
        items += chapterRoutes
            .filter { !parentNames.contains($0.seriesName) }
            .map { Item(route: $0, chapters: []) }

        let itemsByDifficulty = Dictionary(grouping: items) { $0.route.difficulty }
        sections = RouteDifficulty.allCases
            .sorted { $0 < $1 }
            .compactMap { difficulty in
                guard let group = itemsByDifficulty[difficulty], !group.isEmpty else { return nil }
                // 组内按里程升序；系列整体排在一起（父线路自身的里程参与排序）。
                return Section(
                    difficulty: difficulty,
                    items: group.sorted { $0.route.totalDistance < $1.route.totalDistance }
                )
            }
    }
}
