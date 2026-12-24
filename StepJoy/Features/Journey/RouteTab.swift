//
//  RouteTab.swift
//  StepJoy
//
//  职责：在当前旅程卡片切换线路，展示线路地图、当前路段和节点时间线。
//  依赖：CurrentJourneyCard、MapRouteCard、NodeTimeline、MainViewModel。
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
            Group {
                if let route = currentRoute {
                    let nodes = viewModel.journey.displayModel?.nodes ?? []
                    AdaptivePage {
                        CurrentJourneyCard(
                            route: route,
                            nodes: nodes,
                            doneDistance: userDistance,
                            averageDailyDistance: viewModel.activity.recentAvgDailyDistance,
                            onSwitch: { showRouteList = true }
                        )
                        mapCard(route, nodes: nodes)
                        currentSegmentCard.pageColumn(.secondary)
                        nodeTimelineCard(nodes).pageColumn(.secondary)
                    }
                } else {
                    ScrollView {
                        emptyState.padding(.horizontal, 16)
                    }
                    .inVisiblePane()
                }
            }
            .refreshable { await onRefresh() }
            .background(Color.themeBackground)
            .navigationTitle("线路")
            .navigationBarTitleDisplayMode(.inline)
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

    // MARK: - 线路地图和节点

    private func mapCard(_ route: Route, nodes: [NodeDisplayItem]) -> some View {
        MapRouteCard(
            routeID: route.id,
            doneDistance: userDistance,
            coordinates: viewModel.journey.routeCoordinates,
            nodeDistances: viewModel.journey.routeNodeDistances,
            nodes: nodes,
            virtualPosition: viewModel.journey.virtualPosition,
            companion: companion,
            companionPosition: companionPosition,
            companionDistance: companionDistance,
            companionMood: companionMood,
            nodeProgressText: nodeProgressText(nodes),
            onOpenFullScreen: { showFullScreenMap = true }
        )
    }

    /// 已点亮节点数不含起点。节点数据缺失时省略计数。
    private func nodeProgressText(_ nodes: [NodeDisplayItem]) -> String {
        let total = RouteDisplayBuilder.litNodeTotal(nodes)
        guard total > 0 else { return "" }
        let lit = RouteDisplayBuilder.litNodeCount(nodes, doneDistance: userDistance)
        return "已点亮 \(lit)/\(total) 个节点"
    }

    private func nodeTimelineCard(_ nodes: [NodeDisplayItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("节点时间线").font(.system(size: 15, weight: .semibold))
            if !nodes.isEmpty {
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
        let title = Text("\(segment.from.name) → \(segment.to.name)")
            .font(.themeSectionTitle.weight(.bold))
            .foregroundStyle(Color.themePrimaryText)
        let status = Text(segment.isFinished ? "已抵达终点" : "还剩 \(Formatters.distance(segment.remaining))")
            .font(.themeFootnote.weight(.semibold))
            .foregroundStyle(segment.isFinished ? Color.themeLeadGreen : Color.themeAccentText)
            .monospacedDigit()
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                title
                Spacer(minLength: 8)
                status
            }
            VStack(alignment: .leading, spacing: 4) {
                title.fixedSize(horizontal: false, vertical: true)
                status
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
