// 线路选择、搜索、难度筛选与章节展开。
// 依赖 SwiftUI 和当前页面的展示数据。
// 由上层页面提供数据与操作。

import SwiftUI

struct RouteListSheet: View {
    let routes: [Route]
    let currentRoute: Route?
    let routeSummaries: [RouteSummary]
    /// 近 7 天日均行进距离（米）：列表里「约 N 天」的估算基准，0 表示还没有可用数据。
    let averageDailyDistance: Double
    /// 用户昨天步数：没有日均距离时的次优估算来源（nil = 没读到记录）。
    let yesterdaySteps: Int?
    let onSelect: (Route) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var filter: Filter = .all
    /// 已展开章节的主线路。
    @State private var expandedSeries: Set<UUID> = []
    /// 已点开「查看全部」的难度分组。
    @State private var expandedSections: Set<RouteDifficulty> = []

    /// 首屏每个难度分组默认展示的条数。搜索时不限，避免"搜到了却看不见"。
    private static let compactLimit = 3

    /// 列表筛选：难度 + 是否走过。
    private enum Filter: String, CaseIterable, Identifiable {
        case all
        case easy
        case moderate
        case hard
        case started

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return "全部"
            case .easy: return "轻松"
            case .moderate: return "适中"
            case .hard: return "挑战"
            case .started: return "已走过"
            }
        }
    }

    // MARK: - 数据准备

    /// 线路库分组：长线路的章节聚合在父线路条目下并按章序排列。
    private var library: RouteLibrary { RouteLibrary(routes: routes) }

    private var allItems: [RouteLibrary.Item] { library.sections.flatMap(\.items) }

    private var summariesByRouteID: [UUID: RouteSummary] {
        Dictionary(routeSummaries.map { ($0.route.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isSearching: Bool { !trimmedQuery.isEmpty }

    private func summary(for route: Route) -> RouteSummary? { summariesByRouteID[route.id] }

    private func doneDistance(_ route: Route) -> Double { summary(for: route)?.doneDistance ?? 0 }

    // MARK: - 预计天数（「约 N 天」）

    /// 估算基准：近 7 天日均距离 → 昨日步数 → 6,000 步/天（口径见 CompletionEstimator）。
    private var dailyDistanceBasis: CompletionEstimator.DailyDistanceBasis {
        CompletionEstimator.dailyDistanceBasis(
            averageDailyDistance: averageDailyDistance,
            yesterdaySteps: yesterdaySteps
        )
    }

    /// 线路行尾部的「 · 约 N 天」：走完的线路与无法估算时不追加，避免出现悬空分隔符。
    private func estimateSuffix(_ route: Route) -> String {
        let remaining = route.totalDistance - doneDistance(route)
        guard remaining > 0,
              let caption = CompletionEstimator.caption(remainingDistance: remaining, basis: dailyDistanceBasis)
        else { return "" }
        return " · \(caption)"
    }

    /// 完成度百分比（0~100）。
    /// 注意：RouteSummary.percent 已经是百分比，不要再乘 100，否则会显示成"4800%"。
    private func percent(for route: Route) -> Double {
        min(max(summary(for: route)?.percent ?? 0, 0), 100)
    }

    private func progressFraction(for route: Route) -> Double { percent(for: route) / 100 }

    private func isCurrent(_ route: Route) -> Bool { currentRoute?.id == route.id }

    /// 条目是否走过：主线路本身有进度，或它的任意章节有进度。
    private func hasProgress(_ item: RouteLibrary.Item) -> Bool {
        if doneDistance(item.route) > 0 { return true }
        return item.chapters.contains { doneDistance($0) > 0 }
    }

    /// 搜索命中：线路名 / 章节短标题 / 节点名。
    private func matchesQuery(_ route: Route) -> Bool {
        guard isSearching else { return true }
        if route.name.localizedStandardContains(trimmedQuery) { return true }
        if route.chapterTitle.localizedStandardContains(trimmedQuery) { return true }
        return route.segments.contains { $0.node.name.localizedStandardContains(trimmedQuery) }
    }

    private func matches(_ item: RouteLibrary.Item, filter: Filter) -> Bool {
        switch filter {
        case .all: return true
        case .easy: return item.route.difficulty == .easy
        case .moderate: return item.route.difficulty == .moderate
        case .hard: return item.route.difficulty == .hard
        case .started: return hasProgress(item)
        }
    }

    private func count(for filter: Filter) -> Int {
        allItems.filter { matches($0, filter: filter) }.count
    }

    /// 通过筛选与搜索的条目（未应用"每组 3 条"的收缩）。
    private func matchedItems(in section: RouteLibrary.Section) -> [RouteLibrary.Item] {
        section.items.filter { item in
            guard matches(item, filter: filter) else { return false }
            guard isSearching else { return true }
            return matchesQuery(item.route) || item.chapters.contains { matchesQuery($0) }
        }
    }

    /// 本分组实际展示的条目：搜索或已点开"查看全部"时全量，否则只取前 3 条。
    private func visibleItems(in section: RouteLibrary.Section) -> [RouteLibrary.Item] {
        let matched = matchedItems(in: section)
        guard !isSearching, !expandedSections.contains(section.difficulty) else { return matched }
        return Array(matched.prefix(Self.compactLimit))
    }

    private var visibleItemCount: Int {
        library.sections.reduce(0) { $0 + visibleItems(in: $1).count }
    }

    private var hasAnySeries: Bool { allItems.contains { $0.isSeries } }

    /// 系列条目要展示的章节行：搜索时只列命中的章节，否则列全部章节。
    private func chaptersToShow(_ item: RouteLibrary.Item) -> [Route] {
        guard isSearching else { return item.chapters }
        return item.chapters.filter { matchesQuery($0) }
    }

    private func showsChapters(_ item: RouteLibrary.Item) -> Bool {
        guard item.isSeries else { return false }
        if isSearching { return !chaptersToShow(item).isEmpty }
        return expandedSeries.contains(item.route.id)
    }

    private func showsMoreButton(in section: RouteLibrary.Section) -> Bool {
        guard !isSearching else { return false }
        return matchedItems(in: section).count > visibleItems(in: section).count
    }

    /// 主线路行的副标题：独立线路给可点亮节点数、里程与预计天数。
    /// 节点数用 `litNodeTotal`（不含起点），与首页／线路页「已点亮 n/m」的分母保持一致。
    private func singleMeta(_ route: Route) -> String {
        let nodeTotal = RouteDisplayBuilder.litNodeTotal(nodeCount: route.segments.count)
        return "\(nodeTotal) 个节点 · \(Formatters.kilometersRounded(route.totalDistance)) km\(estimateSuffix(route))"
    }

    /// 长线路行的副标题：整条线路的里程 + 章节规模（有已完成章节时给出进度）+ 预计天数。
    private func seriesMeta(_ item: RouteLibrary.Item) -> String {
        let total = item.chapters.count
        let finished = item.chapters.filter { progressFraction(for: $0) >= 1 }.count
        let scale = finished > 0 ? "已完成 \(finished)/\(total) 章" : "\(total) 章"
        return "全线 \(Formatters.kilometersRounded(item.route.totalDistance)) km · \(scale)\(estimateSuffix(item.route))"
    }

    // MARK: - 页面

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                controls
                ScrollView {
                    LazyVStack(spacing: 0) {
                        currentCard
                        ForEach(library.sections) { section in
                            sectionView(section)
                        }
                        if isSearching && visibleItemCount == 0 {
                            emptyState
                        }
                        if !isSearching && hasAnySeries {
                            chaptersFootnote
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
            .inVisiblePane()
            .background(Color.themeBackground)
            .navigationTitle("选择线路")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .pagePinnedAction) {
                    Button { dismiss() } label: {
                        Label("完成", systemImage: "checkmark")
                    }
                    .tint(Color.themeAccentText)
                }
            }
        }
    }

    /// 顶部固定区：搜索 + 难度筛选。选中态用实色强调底 + 页面底色文字（深浅色模式都够对比度）。
    private var controls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.themeTertiaryText)
                TextField("搜索线路 / 章节 / 节点", text: $query)
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themePrimaryText)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .accessibilityIdentifier("route.search")
                if isSearching {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.themeTertiaryText)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清除搜索")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(Color.themeCard)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .stroke(Color.themeTrack, lineWidth: 1)
            )
            .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(Filter.allCases) { option in
                        let isSelected = filter == option
                        Button {
                            filter = option
                        } label: {
                            Text("\(option.title) \(count(for: option))")
                                .font(.themeCaption.weight(.semibold))
                                .foregroundStyle(isSelected ? Color.themeBackground : Color.themeSecondaryText)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule().fill(isSelected ? Color.themeAccentText : Color.themeCard)
                                )
                                .overlay(
                                    Capsule().stroke(isSelected ? .clear : Color.themeTrack, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(option.title)，\(count(for: option)) 条")
                        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.top, 2)
        .padding(.bottom, 10)
    }

    /// 当前线路置顶一行：先回答"我在哪"，再让用户挑别的。
    @ViewBuilder
    private var currentCard: some View {
        if let route = currentRoute, filter == .all, !isSearching {
            HStack(spacing: 12) {
                emojiBadge(route.emoji, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(route.name)
                            .font(.themeBody.weight(.semibold))
                            .foregroundStyle(Color.themePrimaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("当前")
                            .font(.themeCaption.weight(.semibold))
                            .foregroundStyle(Color.themeAccentText)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.themeAccent.opacity(0.14))
                            .clipShape(Capsule())
                    }
                    Text("已走 \(Formatters.kilometersRounded(doneDistance(route))) / \(Formatters.kilometersRounded(route.totalDistance)) km · 完成 \(Formatters.percentText(percent(for: route)))%")
                        .font(.themeCaption)
                        .foregroundStyle(Color.themeTertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
            }
            .padding(12)
            .background(Color.themeCard)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
            .padding(.horizontal, 16)
            .padding(.bottom, 4)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("当前线路 \(route.name)，已走 \(Formatters.kilometersRounded(doneDistance(route))) 公里，共 \(Formatters.kilometersRounded(route.totalDistance)) 公里")
        }
    }

    @ViewBuilder
    private func sectionView(_ section: RouteLibrary.Section) -> some View {
        let items = visibleItems(in: section)
        if !items.isEmpty {
            HStack(spacing: 6) {
                Text(section.difficulty.symbol)
                Text(sectionHeaderText(section, items: items))
                Spacer(minLength: 0)
            }
            .font(.themeFootnote)
            .foregroundStyle(Color.themeSecondaryText)
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    itemView(item)
                    if index < items.count - 1 || showsMoreButton(in: section) {
                        Divider().background(Color.themeTrack)
                    }
                }
                if showsMoreButton(in: section) {
                    moreButton(section)
                }
            }
            .background(Color.themeCard)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
            .padding(.horizontal, 16)
        }
    }

    private func sectionHeaderText(_ section: RouteLibrary.Section, items: [RouteLibrary.Item]) -> String {
        let chapters = items.reduce(0) { $0 + $1.chapters.count }
        let base = "\(section.difficulty.title) · \(items.count) 条"
        return chapters > 0 ? base + " · 含 \(chapters) 章" : base
    }

    @ViewBuilder
    private func itemView(_ item: RouteLibrary.Item) -> some View {
        if item.isSeries {
            VStack(spacing: 0) {
                routeRow(item.route, meta: seriesMeta(item))
                // 搜索时章节直接按命中结果展示，不再需要"展开"这一步。
                if !isSearching {
                    chaptersToggle(item)
                }
                if showsChapters(item) {
                    let chapters = chaptersToShow(item)
                    ForEach(Array(chapters.enumerated()), id: \.element.id) { index, chapter in
                        if index > 0 {
                            Divider().background(Color.themeTrack)
                        }
                        chapterRow(chapter)
                    }
                }
            }
        } else {
            routeRow(item.route, meta: singleMeta(item.route))
        }
    }

    /// 线路行：emoji + 名称/信息 + 右侧完成度（百分比 + 细进度条）。走完的行用绿色条区分。
    private func routeRow(_ route: Route, meta: String) -> some View {
        let description = VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(route.name)
                    .font(.themeBody.weight(.medium))
                    .foregroundStyle(Color.themePrimaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if isCurrent(route) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.themeAccentText)
                }
            }
            Text(meta)
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        return Button {
            onSelect(route)
        } label: {
            HStack(spacing: 11) {
                emojiBadge(route.emoji, size: 34)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        description
                        Spacer(minLength: 0)
                        progressColumn(route)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        description
                        progressColumn(route).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(route.name)，\(meta)，完成 \(Formatters.percentText(percent(for: route)))%"
            + (isCurrent(route) ? "，当前线路" : "")
        )
        .accessibilityIdentifier("route.\(route.name)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isCurrent(route) ? [.isSelected] : [])
    }

    /// 系列行下方的"展开/收起章节"：章节默认折叠，避免 17 行章节把线路库撑长。
    private func chaptersToggle(_ item: RouteLibrary.Item) -> some View {
        let isExpanded = showsChapters(item)
        return Button {
            if isExpanded {
                expandedSeries.remove(item.route.id)
            } else {
                expandedSeries.insert(item.route.id)
            }
        } label: {
            HStack(spacing: 6) {
                Text(isExpanded ? "收起章节" : "展开 \(item.chapters.count) 个章节")
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
            }
            .font(.themeFootnote)
            .foregroundStyle(Color.themeAccentText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            isExpanded
            ? "收起 \(item.route.name) 的章节"
            : "展开 \(item.route.name) 的 \(item.chapters.count) 个章节"
        )
        .accessibilityAddTraits(isExpanded ? [.isSelected] : [])
    }

    /// 章节行：左侧竖轨 + 暖色底，表明它挂在上面那条长线路下，且进度独立。
    private func chapterRow(_ chapter: Route) -> some View {
        let description = VStack(alignment: .leading, spacing: 2) {
            Text(chapter.chapterTitle)
                .font(.themeFootnote.weight(.medium))
                .foregroundStyle(Color.themePrimaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(Formatters.kilometersRounded(chapter.totalDistance)) km\(estimateSuffix(chapter))")
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        return Button {
            onSelect(chapter)
        } label: {
            HStack(spacing: 10) {
                Text(chapterBadgeText(chapter))
                    .font(.themeCaption.weight(.semibold))
                    .foregroundStyle(Color.themeAccentText)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.themeAccent.opacity(0.14))
                    .clipShape(Capsule())
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        description
                        Spacer(minLength: 0)
                        progressColumn(chapter)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        description
                        progressColumn(chapter).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            .padding(.leading, 18)
            .padding(.trailing, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(Color.themeCardWarm.opacity(0.45))
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(Color.themeAccent.opacity(0.35))
                    .frame(width: 2)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(chapter.seriesName) \(chapterBadgeText(chapter)) \(chapter.chapterTitle)，"
            + "\(Formatters.kilometersRounded(chapter.totalDistance)) 公里，"
            + "完成 \(Formatters.percentText(percent(for: chapter)))%"
            + (isCurrent(chapter) ? "，当前线路" : "")
        )
        .accessibilityAddTraits(isCurrent(chapter) ? [.isSelected] : [])
    }

    private func chapterBadgeText(_ route: Route) -> String {
        guard let info = route.chapterInfo else { return "章节" }
        return "第 \(info.index) 章"
    }

    /// 完成度列：百分比 + 细进度条（走完转绿）。
    private func progressColumn(_ route: Route) -> some View {
        // 用未取整的比例判断"走完"、用一位小数展示：先取整再比较会把 99.9% 也判成走完。
        let percentValue = percent(for: route)
        return VStack(alignment: .trailing, spacing: 4) {
            Text("\(Formatters.percentText(percentValue))%")
                .font(.themeCaption)
                .monospacedDigit()
                .foregroundStyle(Color.themeAccentText)
            ProgressTrack(
                progress: progressFraction(for: route),
                height: 4,
                fill: percentValue >= 100 ? Color.themeLeadGreen : Color.themeAccent
            )
            .frame(width: 56)
        }
    }

    private func emojiBadge(_ emoji: String, size: CGFloat) -> some View {
        Text(emoji)
            .font(.system(size: size * 0.53))
            .frame(width: size, height: size)
            .background(Color.themeCardWarm)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.32))
            .accessibilityHidden(true)
    }

    private func moreButton(_ section: RouteLibrary.Section) -> some View {
        let total = matchedItems(in: section).count
        return Button {
            expandedSections.insert(section.difficulty)
        } label: {
            Text("查看全部 \(total) 条")
                .font(.themeFootnote)
                .foregroundStyle(Color.themeAccentText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("展开\(section.difficulty.title)分组的全部 \(total) 条线路")
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 24))
                .foregroundStyle(Color.themeTertiaryText)
            Text("没有符合条件的线路")
                .font(.themeBody)
                .foregroundStyle(Color.themeSecondaryText)
            Text("换个关键词，或把筛选切回「全部」")
                .font(.themeFootnote)
                .foregroundStyle(Color.themeTertiaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private var chaptersFootnote: some View {
        Text("长线路已按行进顺序拆成章节：可整条走，也可以只走其中一章。章节与整条线路的进度各自独立累计——走章节不会让整条线路的进度增加。")
            .font(.themeCaption)
            .foregroundStyle(Color.themeTertiaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 20)
            .padding(.top, 14)
    }
}
