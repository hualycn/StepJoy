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
    let companionDistance: Double
    /// 伙伴在线路上的虚拟坐标（nil 表示尚未开始行进或线路无坐标）
    let companionPosition: (latitude: Double, longitude: Double)?
    /// 下拉刷新：重新同步健康数据
    let onRefresh: () async -> Void
    let onSelectRoute: (Route) -> Void

    @State private var showRouteList = false
    @State private var showFullScreenMap = false

    private var currentRoute: Route? { viewModel.journey.currentRoute }
    private var currentProgress: RouteProgress? { viewModel.journey.currentProgress }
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
                                Text(route.chapterTitle)
                                    .font(.themeBody.weight(.semibold))
                                    .foregroundStyle(Color.themeAccentText)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .minimumScaleFactor(0.75)
                                // 工具栏按钮的标签同样会被 tint 染色，这里显式取主题强调色。
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.themeAccentText.opacity(0.7))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            // 底色用品牌暖橙的浅色：按钮长在白色导航栏上，白色药丸会"糊"进栏里看不出边界；
                            // 换成浅橙后既和导航栏分层，也与首页「切换」按钮同一种视觉语言。
                            .background(Color.themeAccent.opacity(0.14))
                            .clipShape(Capsule())
                        }
                        .accessibilityIdentifier("journey.routePicker")
                    }
                }
            }
            .sheet(isPresented: $showRouteList) {
                RouteListSheet(
                    routes: routes,
                    currentRoute: currentRoute,
                    routeSummaries: viewModel.journey.routeSummaries,
                    averageDailyDistance: viewModel.activity.recentAvgDailyDistance,
                    yesterdaySteps: viewModel.activity.yesterdaySteps
                ) { route in
                    onSelectRoute(route)
                    showRouteList = false
                }
                .appAppearance()
            }
            // 全屏地图用 sheet：内部已声明 presentationDetents/拖拽指示，
            // 放在 sheet 里才能真正支持下滑关闭，不会出现"只能点完成"的封闭感。
            .sheet(isPresented: $showFullScreenMap) {
                if let route = currentRoute {
                    RouteMapFullScreenView(
                        routeName: route.name,
                        totalDistance: route.totalDistance,
                        doneDistance: userDistance,
                        coordinates: viewModel.journey.routeCoordinates,
                        nodeDistances: viewModel.journey.routeNodeDistances,
                        nodes: viewModel.journey.displayModel?.nodes ?? [],
                        virtualPosition: viewModel.journey.virtualPosition,
                        companion: companion,
                        companionPosition: companionPosition,
                        companionDistance: companionDistance,
                        companionMood: companionMood
                    )
                    .appAppearance()
                }
            }
        }
    }

    // MARK: - 统计卡片（进度 / 距离 / 预计完成）

    private func statsCards(_ route: Route) -> some View {
        HStack(spacing: 10) {
            statCard(
                value: "\(Formatters.percentText(viewModel.journey.overallProgressFraction * 100))%",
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

    /// 预估完成天数：剩余距离 / 近 7 天日均距离（口径见 CompletionEstimator）
    private func estimatedDaysText(route: Route) -> String {
        CompletionEstimator.text(
            remainingDistance: route.totalDistance - userDistance,
            averageDailyDistance: viewModel.activity.recentAvgDailyDistance
        )
    }

    private func mapCard(_ route: Route) -> some View {
        MapRouteCard(
            routeID: route.id,
            routeName: route.name,
            doneDistance: userDistance,
            totalDistance: route.totalDistance,
            coordinates: viewModel.journey.routeCoordinates,
            nodeDistances: viewModel.journey.routeNodeDistances,
            nodes: viewModel.journey.displayModel?.nodes ?? [],
            virtualPosition: viewModel.journey.virtualPosition,
            companion: companion,
            companionPosition: companionPosition,
            companionDistance: companionDistance,
            companionMood: companionMood,
            nodeProgressText: nodeProgressText,
            onOpenFullScreen: { showFullScreenMap = true }
        )
    }

    /// 已点亮节点数（**不含起点**，口径见 RouteDisplayBuilder.litNodeTotal），
    /// 用于替代重复的"进度详情"卡片；节点数据缺失时返回空串，让标题只留线路名。
    private var nodeProgressText: String {
        let nodes = viewModel.journey.displayModel?.nodes ?? []
        let total = RouteDisplayBuilder.litNodeTotal(nodes)
        guard total > 0 else { return "" }
        let lit = RouteDisplayBuilder.litNodeCount(nodes, doneDistance: userDistance)
        return "已点亮 \(lit)/\(total) 个节点"
    }

    private var nodeTimelineCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("节点时间线").font(.system(size: 15, weight: .semibold))
            if let nodes = viewModel.journey.displayModel?.nodes, !nodes.isEmpty {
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
        if let segment = viewModel.journey.segment {
            // 标题放在卡片内：与「节点时间线」等卡片保持一致，避免出现与卡片脱离的孤零零标题。
            VStack(alignment: .leading, spacing: 14) {
                Text("当前路段")
                    .font(.themeSectionTitle)
                    .foregroundStyle(Color.themeSecondaryText)

                segmentHeader(segment)
                SegmentEndpoints(segment: segment)

                if !segment.to.nodeDescription.isEmpty {
                    Text(segment.to.nodeDescription)
                        .font(.themeBody)
                        .foregroundStyle(Color.themeSecondaryText)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SegmentProgress(segment: segment)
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

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "map").font(.system(size: 48)).foregroundStyle(Color.themeAccent.opacity(0.5))
            Text("还没有选择线路").font(.themeSectionTitle)
            Text("选择一条线路开始你的云旅行").font(.themeBody).foregroundStyle(.secondary)
            Button(action: { showRouteList = true }) {
                Text("选择线路").font(.themeBody.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 24).padding(.vertical, 10)
                    .background(Color.themeAccentFill).clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 60)
    }
}
