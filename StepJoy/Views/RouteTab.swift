//
//  RouteTab.swift
//  StepJoy
//
//  职责：线路 Tab（线路选择器 + 地图 + 当前路段 + 节点时间线），数据来自 MainViewModel。
//       同一组数字只保留一处：顶部三张数据卡负责整体进度/已走距离/预计完成，
//       地图卡标题只负责线路名与节点点亮进度，避免与数据卡重复。
//       「当前路段」卡片聚焦"这一段走到哪了"：上一站 → 下一站、段内进度、剩余距离与伙伴视角。
//  依赖：MapRouteCard、NodeTimeline、MainViewModel。
//  被谁使用：RootTabView。
//

import SwiftUI

struct RouteTab: View {
    let viewModel: MainViewModel
    let routes: [Route]
    let companion: Companion?
    let companionProgresses: [CompanionRouteProgress]
    let companionDistance: Double
    /// 伙伴在线路上的虚拟坐标（nil 表示尚未开始行进或线路无坐标）
    let companionPosition: (latitude: Double, longitude: Double)?
    /// 下拉刷新：重新同步健康数据
    let onRefresh: () async -> Void
    let onSelectRoute: (Route) -> Void

    @State private var showRouteList = false
    @State private var showFullScreenMap = false

    private var currentRoute: Route? { viewModel.currentRoute }
    private var currentProgress: RouteProgress? { viewModel.currentProgress }
    private var userDistance: Double { currentProgress?.totalDistance ?? 0 }

    private var companionMood: CompanionMood {
        CompanionMoodEngine().calculateMood(userDistance: userDistance, companionDistance: companionDistance)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let route = currentRoute {
                    VStack(spacing: 14) {
                        statsCards(route)
                        mapCard(route)
                        currentSegmentCard
                        nodeTimelineCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                } else {
                    emptyState
                }
            }
            .refreshable { await onRefresh() }
            .background(Color.themeBackground)
            .navigationTitle("线路")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if let route = currentRoute {
                        Button(action: { showRouteList = true }) {
                            HStack(spacing: 6) {
                                Text(route.emoji).font(.system(size: 17))
                                Text(route.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary)
                                // 工具栏按钮的标签同样会被 tint 染色，这里显式取主题次要文字色。
                                Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.themeSecondaryText)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.themeCard)
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
                        }
                    }
                }
            }
            .sheet(isPresented: $showRouteList) {
                RouteListSheet(
                    routes: routes,
                    currentRoute: currentRoute,
                    routeSummaries: viewModel.routeSummaries
                ) { route in
                    onSelectRoute(route)
                    showRouteList = false
                }
            }
            // 全屏地图用 sheet：内部已声明 presentationDetents/拖拽指示，
            // 放在 sheet 里才能真正支持下滑关闭，不会出现"只能点完成"的封闭感。
            .sheet(isPresented: $showFullScreenMap) {
                if let route = currentRoute {
                    RouteMapFullScreenView(
                        routeName: route.name,
                        totalDistance: route.totalDistance,
                        doneDistance: userDistance,
                        coordinates: viewModel.routeCoordinates,
                        nodeDistances: viewModel.routeNodeDistances,
                        nodes: viewModel.displayModel?.nodes ?? [],
                        virtualPosition: viewModel.virtualPosition
                    )
                }
            }
        }
    }

    // MARK: - 统计卡片（进度 / 距离 / 预计完成）

    private func statsCards(_ route: Route) -> some View {
        HStack(spacing: 10) {
            statCard(
                value: "\(Int(viewModel.progressResult.overallPercent))%",
                label: "整体进度",
                valueColor: Color.themeAccentText
            )
            statCard(
                value: "\(Formatters.kilometers(userDistance))km",
                label: "已走距离",
                valueColor: Color.themeAccentText
            )
            statCard(
                value: estimatedDaysText(route: route),
                label: "预计完成",
                valueColor: Color.themeAccentText
            )
        }
    }

    private func statCard(value: String, label: String, valueColor: Color) -> some View {
        VStack(spacing: 6) {
            Text(value).font(.themeMetricMedium).foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label).font(.themeFootnote).foregroundStyle(Color.themeSecondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.small).fill(Color.themeCard))
        .accessibilityElement(children: .combine)
    }

    /// 预估完成天数：剩余距离 / 最近7天日均距离
    private func estimatedDaysText(route: Route) -> String {
        let remaining = max(route.totalDistance - userDistance, 0)
        if remaining <= 0 { return "已完成" }
        // 数据不足时不要给"999+天"这类打击性数字，改为中性说明。
        guard viewModel.recentAvgDailyDistance > 0 else { return "积累中" }
        let days = ceil(remaining / viewModel.recentAvgDailyDistance)
        return days > 365 ? "一年+" : "\(Int(max(days, 1)))天"
    }

    private func mapCard(_ route: Route) -> some View {
        MapRouteCard(
            routeID: route.id,
            routeName: route.name,
            doneDistance: userDistance,
            totalDistance: route.totalDistance,
            coordinates: viewModel.routeCoordinates,
            nodeDistances: viewModel.routeNodeDistances,
            nodes: viewModel.displayModel?.nodes ?? [],
            virtualPosition: viewModel.virtualPosition,
            companion: companion,
            companionPosition: companionPosition,
            companionDistance: companionDistance,
            companionMood: companionMood,
            nodeProgressText: nodeProgressText,
            onOpenFullScreen: { showFullScreenMap = true }
        )
    }

    /// 已点亮节点数（含起点），用于替代重复的"进度详情"卡片。
    private var nodeProgressText: String {
        let nodes = viewModel.displayModel?.nodes ?? []
        guard !nodes.isEmpty else { return "" }
        let lit = nodes.filter { $0.status == .completed || $0.status == .current }.count
        return "已点亮 \(lit)/\(nodes.count) 个节点"
    }

    private var nodeTimelineCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("节点时间线").font(.system(size: 15, weight: .semibold))
            if let nodes = viewModel.displayModel?.nodes, !nodes.isEmpty {
                NodeTimeline(nodes: nodes)
            } else {
                Text("暂无节点数据").font(.system(size: 15)).foregroundStyle(.secondary)
            }
        }
        .padding(14).background(Color.themeCard).clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }

    // MARK: - 当前路段

    /// 当前路段卡片：上一站 → 下一站、段内进度与剩余距离（不含伙伴信息，伙伴状态见伙伴页）。
    /// 节点不足两个（无数据）时不展示，避免出现空壳卡片。
    @ViewBuilder
    private var currentSegmentCard: some View {
        if let segment = RouteDisplayBuilder.segmentDisplay(
            nodes: viewModel.displayModel?.nodes ?? [],
            result: viewModel.progressResult,
            doneDistance: userDistance
        ) {
            // 标题放在卡片内：与「节点时间线」等卡片保持一致，避免出现与卡片脱离的孤零零标题。
            VStack(alignment: .leading, spacing: 14) {
                Text("当前路段")
                    .font(.themeSectionTitle)
                    .foregroundStyle(Color.themeSecondaryText)

                segmentHeader(segment)
                segmentEndpoints(segment)

                if !segment.to.nodeDescription.isEmpty {
                    Text(segment.to.nodeDescription)
                        .font(.themeBody)
                        .foregroundStyle(Color.themeSecondaryText)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                segmentProgressBar(segment)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.themeCard)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
            .accessibilityElement(children: .contain)
        }
    }

    private func segmentHeader(_ segment: SegmentDisplayItem) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            // 主行用 17pt 粗体（原为 20pt），避免内层内容比卡片/线路标题还重
            Text("\(segment.from.name) → \(segment.to.name)")
                .font(.themeSectionTitle.weight(.bold))
                .foregroundStyle(Color.themePrimaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            if segment.isFinished {
                Text("已抵达终点")
                    .font(.themeFootnote.weight(.semibold))
                    .foregroundStyle(Color.themeLeadGreen)
            } else {
                Text("还剩 \(Formatters.distance(segment.remaining))")
                    .font(.themeFootnote.weight(.semibold))
                    .foregroundStyle(Color.themeAccentText)
                    .monospacedDigit()
            }
        }
    }

    /// 两个端点方框：左 = 上一个已到达节点，右 = 下一个目标节点。
    private func segmentEndpoints(_ segment: SegmentDisplayItem) -> some View {
        HStack(spacing: 8) {
            endpointBox(
                node: segment.from,
                caption: segment.from.status == .completed ? "已到达" : "起点"
            )

            Image(systemName: "arrow.right")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Color.themeAccentText)
                .accessibilityHidden(true)

            endpointBox(
                node: segment.to,
                caption: segment.isFinished ? "已到达" : "目标"
            )
        }
    }

    private func endpointBox(node: NodeDisplayItem, caption: String) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                if !node.emoji.isEmpty {
                    Text(node.emoji).font(.system(size: 15))
                }
                Text(node.name)
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(Color.themePrimaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text("\(caption) · \(Formatters.kilometersRounded(node.distanceFromStart)) km")
                .font(.themeCaption)
                .foregroundStyle(Color.themeSecondaryText)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.small)
                .fill(Color.themeBackground)
        )
        .accessibilityElement(children: .combine)
    }

    /// 段内进度条 + 三段式标注（已走 / 百分比 / 剩余）。
    private func segmentProgressBar(_ segment: SegmentDisplayItem) -> some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.themeTrack)
                        .frame(height: 8)
                    Capsule()
                        .fill(Color.themeAccent)
                        .frame(width: geo.size.width * segment.percent / 100, height: 8)
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)

            HStack {
                Text("已走 \(Formatters.distance(segment.covered))")
                Spacer()
                Text("剩余 \(Formatters.distance(segment.remaining))")
            }
            .overlay {
                Text("\(Int(segment.percent))%")
            }
            .font(.themeCaption)
            .foregroundStyle(Color.themeSecondaryText)
            .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "本段已走 \(Formatters.distance(segment.covered))，完成 \(Int(segment.percent))%，剩余 \(Formatters.distance(segment.remaining))"
        )
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "map").font(.system(size: 48)).foregroundStyle(Color.themeAccent.opacity(0.5))
            Text("还没有选择线路").font(.themeSectionTitle)
            Text("选择一条线路开始你的云旅行").font(.themeBody).foregroundStyle(.secondary)
            Button(action: { showRouteList = true }) {
                Text("选择线路").font(.themeBody.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 24).padding(.vertical, 10)
                    .background(Color.themeAccentText).clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 60)
    }
}

// MARK: - 线路列表 Sheet

struct RouteListSheet: View {
    let routes: [Route]
    let currentRoute: Route?
    let routeSummaries: [RouteSummary]
    let onSelect: (Route) -> Void

    @Environment(\.dismiss) private var dismiss

    /// 线路库分组：长线路的章节聚合在父线路条目下并按章序排列，不再各占一行与无关线路混排。
    private var library: RouteLibrary { RouteLibrary(routes: routes) }

    /// 列表行：独立线路 / 长线路父线路 / 章节。
    private enum Row: Identifiable {
        case single(Route)
        case parent(Route, chapters: [Route])
        case chapter(Route)

        var id: UUID {
            switch self {
            case .single(let route), .parent(let route, _), .chapter(let route):
                return route.id
            }
        }
    }

    /// 分区内的行序列：系列展开为"父线路行 + 按章序的章节行"，因此父线路与它的章节永远相邻同序。
    private func rows(in section: RouteLibrary.Section) -> [Row] {
        section.items.flatMap { item -> [Row] in
            guard item.isSeries else { return [.single(item.route)] }
            return [.parent(item.route, chapters: item.chapters)] + item.chapters.map { Row.chapter($0) }
        }
    }

    /// 线路完成度百分比（0~100）。
    /// 注意：RouteSummary.percent 已经是百分比，不要再乘 100，
    /// 否则会显示成"4800%"这种超过 100% 的值。
    private func percent(for route: Route) -> Double {
        let raw = routeSummaries.first(where: { $0.route.id == route.id })?.percent ?? 0
        return min(max(raw, 0), 100)
    }

    /// 进度条填充比例（0~1）
    private func progressFraction(for route: Route) -> Double {
        percent(for: route) / 100
    }

    /// 该线路是否已走完（用于父线路行上的"已完成 n/m 章"）。
    private func isFinished(_ route: Route) -> Bool {
        guard route.totalDistance > 0 else { return false }
        let done = routeSummaries.first(where: { $0.route.id == route.id })?.doneDistance ?? 0
        return done >= route.totalDistance
    }

    /// 节点个数：节点即线路上可点亮的里程碑，选线路时是最直观的"内容量"参考。
    private func nodeCountText(for route: Route) -> String {
        "\(route.segments.count) 个节点"
    }

    private func isCurrent(_ route: Route) -> Bool { currentRoute?.id == route.id }

    var body: some View {
        NavigationStack {
            List {
                ForEach(library.sections) { section in
                    Section {
                        ForEach(rows(in: section)) { row in
                            rowView(row)
                        }
                    } header: {
                        sectionHeader(section.difficulty)
                    } footer: {
                        if section.containsSeries {
                            Text("长线路已按行进顺序拆成章节：可整条走，也可以只走其中一章。")
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("选择线路")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .tint(Color.themeAccentText)
                }
            }
        }
    }

    private func sectionHeader(_ difficulty: RouteDifficulty) -> some View {
        HStack(spacing: 6) {
            Text(difficulty.symbol)
            Text(difficulty.title).font(.themeBody.weight(.semibold))
        }
        .foregroundStyle(Color.themeSecondaryText)
    }

    @ViewBuilder
    private func rowView(_ row: Row) -> some View {
        switch row {
        case .single(let route):
            routeRow(route)
        case .parent(let route, let chapters):
            seriesParentRow(route, chapters: chapters)
        case .chapter(let route):
            chapterRow(route)
        }
    }

    /// 独立线路行（非长线路系列）。
    private func routeRow(_ route: Route) -> some View {
        Button(action: { onSelect(route) }) {
            HStack(spacing: 12) {
                Text(route.emoji).font(.system(size: 28))
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(route.name).font(.themeSectionTitle).foregroundStyle(.primary)
                        Spacer()
                        currentMark(route)
                    }
                    Text("\(Formatters.kilometers(route.totalDistance)) km · \(nodeCountText(for: route))")
                        .font(.themeFootnote)
                        .foregroundStyle(Color.themeSecondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    progressBar(for: route)
                }
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    /// 长线路父线路行：走的是整条线路，副标题交代章节规模与已完成章数。
    private func seriesParentRow(_ route: Route, chapters: [Route]) -> some View {
        let finished = chapters.filter { isFinished($0) }.count
        // 父线路行给的是"整条线路"的信息：全长 + 节点总数 + 章节规模（有已完成章节时附上进度）。
        let caption = "全线 \(Formatters.kilometers(route.totalDistance)) km · \(nodeCountText(for: route)) · 共 \(chapters.count) 章"
            + (finished > 0 ? " · 已完成 \(finished)/\(chapters.count) 章" : "")

        return Button(action: { onSelect(route) }) {
            HStack(spacing: 12) {
                Text(route.emoji).font(.system(size: 28))
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(route.name).font(.themeSectionTitle).foregroundStyle(.primary)
                        Spacer()
                        currentMark(route)
                    }
                    Text(caption)
                        .font(.themeFootnote)
                        .foregroundStyle(Color.themeSecondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    progressBar(for: route)
                }
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    /// 章节行：用左侧竖轨挂在父线路下，行内只保留章序与短标题，避免重复父线路名。
    private func chapterRow(_ route: Route) -> some View {
        Button(action: { onSelect(route) }) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    chapterBadge(route)
                    Text(route.chapterTitle)
                        .font(.themeBody.weight(.semibold))
                        .foregroundStyle(Color.themePrimaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Spacer(minLength: 4)
                    Text("\(Formatters.kilometers(route.totalDistance)) km · \(nodeCountText(for: route))")
                        .font(.themeCaption)
                        .foregroundStyle(Color.themeSecondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        // 元信息优先完整显示，挤不下时先压缩左侧标题。
                        .layoutPriority(1)
                    currentMark(route)
                }
                progressBar(for: route, height: 3)
            }
            .padding(.vertical, 4)
            .padding(.leading, 14)
            // 竖轨用 overlay：高度永远等于章节行内容高度，不受动态字体与列表布局影响。
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.themeAccent.opacity(0.3))
                    .frame(width: 3)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(route.seriesName) \(chapterBadgeText(route)) \(route.chapterTitle)，"
            + "\(Formatters.kilometers(route.totalDistance)) 公里，\(route.segments.count) 个节点，"
            + "完成 \(Int(percent(for: route).rounded()))%"
        )
    }

    /// 章序徽标（第 1 章 / 第 1/4 章）。
    private func chapterBadge(_ route: Route) -> some View {
        Text(chapterBadgeText(route))
            .font(.themeCaption.weight(.semibold))
            .foregroundStyle(Color.themeAccentText)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Color.themeAccent.opacity(0.12))
            .clipShape(Capsule())
    }

    private func chapterBadgeText(_ route: Route) -> String {
        guard let info = route.chapterInfo else { return "章节" }
        return "第\(info.index)章"
    }

    @ViewBuilder
    private func currentMark(_ route: Route) -> some View {
        if isCurrent(route) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.themeAccentText)
        }
    }

    /// 完成进度条 + 百分比（各行共用同一视觉）。
    private func progressBar(for route: Route, height: CGFloat = 4) -> some View {
        HStack(spacing: 6) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: height / 2)
                        .fill(Color.gray.opacity(0.15))
                        .frame(height: height)
                    RoundedRectangle(cornerRadius: height / 2)
                        .fill(Color.themeAccent)
                        .frame(width: geo.size.width * progressFraction(for: route), height: height)
                }
            }
            .frame(height: height)
            Text("\(Int(percent(for: route).rounded()))%")
                .font(.themeCaption)
                .monospacedDigit()
                .foregroundStyle(Color.themeAccentText)
        }
    }
}
