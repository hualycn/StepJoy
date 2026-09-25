//
//  RoutePickerSheet.swift
//  StepJoy
//
//  职责：线路切换列表。按难度分组（轻松 → 适中 → 挑战），组内每条线路一张卡片，
//       展示总进度并可展开查看其全部节点（竖线颜色与主界面一致）。
//  依赖：Theme、Formatters、RouteSummary、Route、RouteDisplayBuilder、SegmentBar、NodeStatus。
//  被谁使用：MainScreen。
//

import SwiftUI

struct RoutePickerSheet: View {
    let summaries: [RouteSummary]
    let currentRouteID: UUID?
    let onSelect: (Route) -> Void

    @State private var expandedID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    ForEach(grouped, id: \.difficulty) { group in
                        VStack(alignment: .leading, spacing: 10) {
                            groupHeader(group.difficulty, count: group.summaries.count)

                            ForEach(group.summaries) { summary in
                                routeCard(summary)
                            }
                        }
                    }
                }
                .padding(.bottom, 8)
            }
        }
        .padding(20)
        // 不透明主题底色：覆盖系统 sheet 的半透明材质，避免暗色模式下透出主页内容。
        .background(Theme.Colors.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .onAppear {
            // 默认展开当前线路，其余收起。
            if expandedID == nil { expandedID = currentRouteID }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("选择线路")
                .font(.headline)
                .foregroundStyle(Theme.Colors.ink)
            Text("按难度分组，点击卡片切换线路，右侧箭头查看节点")
                .font(.caption)
                .foregroundStyle(Theme.Colors.inkSoft)
        }
    }

    /// 按难度分组并按 轻松 → 适中 → 挑战 排序，仅保留有线路的分组。
    private var grouped: [(difficulty: RouteDifficulty, summaries: [RouteSummary])] {
        let dict = Dictionary(grouping: summaries, by: { $0.route.difficulty })
        return RouteDifficulty.allCases.compactMap { dif in
            guard let items = dict[dif], !items.isEmpty else { return nil }
            return (dif, items)
        }
    }

    private func groupHeader(_ difficulty: RouteDifficulty, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(difficulty.symbol)
            Text(difficulty.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.Colors.ink)
            Spacer()
            Text("\(count) 条")
                .font(.caption)
                .foregroundStyle(Theme.Colors.inkSoft)
        }
        .padding(.horizontal, 2)
    }

    private func routeCard(_ summary: RouteSummary) -> some View {
        let route = summary.route
        let isActive = route.id == currentRouteID
        let isExpanded = expandedID == route.id
        let nodes = RouteDisplayBuilder.nodeItems(for: route, doneDistance: summary.doneDistance)

        return VStack(alignment: .leading, spacing: 12) {
            // 头部：左侧整块为“选择线路”按钮，右侧独立为“展开节点”按钮，避免嵌套。
            HStack(spacing: 10) {
                Button {
                    onSelect(route)
                } label: {
                    HStack(spacing: 12) {
                        Text(route.emoji)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(route.name)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Theme.Colors.ink)
                            Text("共 \(nodes.count) 节点 · 全程 \(Formatters.kilometersRounded(route.totalDistance)) km")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.Colors.inkSoft)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 3) {
                            Text("\(Formatters.percent(summary.percent))%")
                                .font(.system(size: 15, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(isActive ? Theme.Colors.accent : Theme.Colors.ink)
                            if isActive {
                                Text("当前")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Theme.Colors.accent)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        expandedID = isExpanded ? nil : route.id
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.Colors.inkSoft)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .frame(width: 30, height: 30)
                        .background(Theme.Colors.track)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isExpanded ? "收起节点" : "展开节点")
            }

            // 整条线路总进度条
            SegmentBar(percent: summary.percent)

            // 展开后的节点竖线列表
            if isExpanded {
                compactNodeList(nodes)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(14)
        .background(isActive ? Theme.Colors.accent.opacity(0.08) : Theme.Colors.panel)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }

    /// 选择页专用的精简节点行：仅区分完成（绿）/未完成（灰），不显示“进行中”。
    private func compactNodeList(_ nodes: [NodeDisplayItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(nodes.enumerated()), id: \.offset) { index, node in
                HStack(alignment: .top, spacing: 10) {
                    nodeColor(node.status)
                        .frame(width: 3)
                        .frame(maxHeight: .infinity)

                    HStack(spacing: 6) {
                        Text(node.name)
                            .font(.system(size: 14, weight: node.status == .completed ? .semibold : .regular))
                            .foregroundStyle(node.status == .completed ? Theme.Colors.ink : Theme.Colors.inkSoft)
                        Spacer()
                        Text("\(Formatters.kilometersRounded(node.distanceFromStart)) km")
                            .font(.system(size: 12))
                            .monospacedDigit()
                            .foregroundStyle(Theme.Colors.inkSoft)
                    }
                    .padding(.bottom, index == nodes.count - 1 ? 0 : 10)
                }
            }
        }
        .padding(.top, 2)
    }

    /// 选择页节点竖线颜色：完成/进行中=主色，未到达=灰色。
    private func nodeColor(_ status: NodeStatus) -> Color {
        status == .completed || status == .current ? Theme.Colors.accent : Theme.Colors.inkSoft.opacity(0.35)
    }
}

#Preview {
    let routes = (try? MockRouteProvider().loadRoutes()) ?? []
    let summaries = routes.enumerated().map { index, route in
        RouteSummary(route: route, doneDistance: index == 0 ? 12000 : 0, percent: index == 0 ? 20 : 0)
    }
    return RoutePickerSheet(summaries: summaries, currentRouteID: routes.first?.id) { _ in }
}
