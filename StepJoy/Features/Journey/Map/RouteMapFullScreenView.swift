//
//  RouteMapFullScreenView.swift
//  StepJoy
//
//  职责：全屏地图页（sheet 呈现）。整条线路分段折线（已走实线 / 当前段虚线 / 未走虚线）
//       + 节点标记（emoji 圆徽五态，按缩放级别控制密度）+ 虚拟位置（脉冲 + 方向）
//       + 伙伴标记 + 点击选中/取消 + 底部横向节点条联动 + 视角跟随开关 + 顶部信息条。
//       与线路页的地图卡保持同一组"演员"（你 + 伙伴），否则点进全屏后伙伴会凭空消失。
//  依赖：Theme、Formatters、NodeDisplayItem、RouteNodeMarker、VirtualPositionMarker、CompanionMarker。
//  被谁使用：MainScreen（全屏入口）。
//

import SwiftUI
import MapKit

struct RouteMapFullScreenView: View {
    let routeName: String
    let totalDistance: Double
    let doneDistance: Double
    let coordinates: [(latitude: Double?, longitude: Double?)]
    let nodeDistances: [Double]
    let nodes: [NodeDisplayItem]
    let virtualPosition: (latitude: Double, longitude: Double)?
    /// 伙伴（nil 表示未启用伙伴功能）
    let companion: Companion?
    /// 伙伴在路线上的坐标（nil 表示伙伴尚未在这条线路上起步）
    let companionPosition: (latitude: Double, longitude: Double)?
    /// 伙伴已行进距离（米），用于判断领先/落后
    let companionDistance: Double
    let companionMood: CompanionMood

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cameraPosition: MapCameraPosition = .automatic
    /// 打开时先给"整条线路全景"，跟随默认关闭：
    /// 否则打开后第一次进度同步（走路时几秒一次）就会把相机拉到你身上，
    /// 用户看到的首屏就不是整条线路了。想看跟随视角点右下角按钮即可。
    @State private var isFollowing = false
    /// 是否已完成首次取景。线路坐标若晚到，用它补一次全景，避免停在不可用的默认相机上。
    @State private var hasFramedRoute = false
    /// 选中节点的行索引。环线首尾为同一节点实体（id 相同），必须按位置区分起点/终点标注。
    @State private var selectedNodeIndex: Int?

    /// 当前选中的展示项（由索引派生，同一 id 出现在两个位置时仍可区分）。
    private var selectedNode: NodeDisplayItem? {
        guard let index = selectedNodeIndex, nodes.indices.contains(index) else { return nil }
        return nodes[index]
    }

    /// 节点标记数据：展示项 + 坐标 + 位置语义。
    private struct NodeAnnotationItem: Identifiable {
        let id: UUID
        let index: Int
        let coordinate: CLLocationCoordinate2D
        let node: NodeDisplayItem
        var isStart: Bool
        var isEnd: Bool
    }

    // MARK: - 派生数据

    private var validCoordinates: [CLLocationCoordinate2D]? {
        let all = coordinates.compactMap { pair -> CLLocationCoordinate2D? in
            guard let lat = pair.latitude, let lon = pair.longitude else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        return all.count == coordinates.count && all.count >= 2 ? all : nil
    }

    /// 下一节点索引：第一个里程 > doneDistance 的节点。
    private var nextNodeIndex: Int? {
        for (index, distance) in nodeDistances.enumerated() where distance > doneDistance {
            return index
        }
        return nil
    }

    /// 已走折线：起点 → … → 最后一个已到达节点 + 虚拟位置（若不在节点上）。
    private var donePolyline: [CLLocationCoordinate2D]? {
        guard let all = validCoordinates else { return nil }
        var points: [CLLocationCoordinate2D] = []
        for (index, coord) in all.enumerated() where index < nodeDistances.count && nodeDistances[index] <= doneDistance {
            points.append(coord)
        }
        if let vp = virtualPosition, let last = points.last {
            let vpCoord = CLLocationCoordinate2D(latitude: vp.latitude, longitude: vp.longitude)
            if abs(last.latitude - vpCoord.latitude) > 0.0000001 || abs(last.longitude - vpCoord.longitude) > 0.0000001 {
                points.append(vpCoord)
            }
        }
        return points.count >= 2 ? points : nil
    }

    /// 当前段：虚拟位置 → 下一节点（橙色虚线，"正走在前方"）。
    private var currentPolyline: [CLLocationCoordinate2D]? {
        guard let all = validCoordinates, let index = nextNodeIndex, index < all.count else { return nil }
        guard let vp = virtualPosition else { return nil }
        let vpCoord = CLLocationCoordinate2D(latitude: vp.latitude, longitude: vp.longitude)
        let next = all[index]
        if abs(vpCoord.latitude - next.latitude) < 0.0000001 && abs(vpCoord.longitude - next.longitude) < 0.0000001 {
            return nil
        }
        return [vpCoord, next]
    }

    /// 未走折线：下一节点 → … → 终点（灰色虚线）。
    private var pendingPolyline: [CLLocationCoordinate2D]? {
        guard let all = validCoordinates, let index = nextNodeIndex else { return nil }
        let rest = Array(all[index...])
        return rest.count >= 2 ? rest : nil
    }

    private var nodeAnnotations: [NodeAnnotationItem] {
        let count = nodes.count
        return zip(nodes, coordinates).enumerated().compactMap { pairIndex, element in
            guard let lat = element.1.latitude, let lon = element.1.longitude else { return nil }
            return NodeAnnotationItem(
                id: element.0.id,
                index: pairIndex,
                coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                node: element.0,
                isStart: pairIndex == 0,
                isEnd: pairIndex == count - 1
            )
        }
    }

    /// 伙伴标记与节点标记重合（误差 120m 内），或与用户标记"并驾齐驱"（差距小于阈值）时，
    /// 把它轻轻挪开并排展示，避免两个标记叠在一起看不清（功能方案 4.3）。
    private var companionMarkerOffset: CGSize {
        guard companionPosition != nil else { return .zero }
        let overlapsNode = RouteDisplayBuilder.overlapsNodeMarker(
            distance: companionDistance,
            nodeDistances: nodeDistances
        )
        let tiedWithUser = abs(companionDistance - doneDistance) < CompanionGap.closeRaceThreshold
        return overlapsNode || tiedWithUser ? CGSize(width: 26, height: 22) : .zero
    }

    /// 虚拟位置行进方向（度，正北 0 顺时针）：取所在段方向。
    private var headingDegrees: Double? {
        guard virtualPosition != nil, let all = validCoordinates,
              let index = nextNodeIndex, index > 0, index < all.count else { return nil }
        let a = all[index - 1]
        let b = all[index]
        let dx = b.longitude - a.longitude
        let dy = b.latitude - a.latitude
        let radians = atan2(dx, dy)
        return radians * 180 / .pi
    }

    private var overallPercent: Double {
        guard totalDistance > 0 else { return 0 }
        return min(max(doneDistance / totalDistance * 100, 0), 100)
    }

    private var fitRect: MKMapRect {
        guard let coords = validCoordinates else { return MKMapRect.null }
        var rect = MKMapRect.null
        for coord in coords {
            let point = MKMapPoint(coord)
            let unit = MKMapRect(x: point.x, y: point.y, width: 0, height: 0)
            rect = rect.isNull ? unit : rect.union(unit)
        }
        // 所有节点坐标几乎重合（单点线路或数据异常）时矩形尺寸为 0，
        // 直接交给 Map 会得到一个不可用的区域，这里撑成最小可视范围。
        let minimumSpan: Double = 5_000
        if rect.width < minimumSpan || rect.height < minimumSpan {
            let center = MKMapPoint(x: rect.midX, y: rect.midY)
            rect = MKMapRect(
                x: center.x - minimumSpan / 2,
                y: center.y - minimumSpan / 2,
                width: minimumSpan,
                height: minimumSpan
            )
        }
        return rect.insetBy(dx: -rect.width * 0.15, dy: -rect.height * 0.15)
    }

    private var followSpan: MKCoordinateSpan {
        guard let coords = validCoordinates else {
            return MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
        }
        let lats = coords.map(\.latitude)
        let lons = coords.map(\.longitude)
        guard let maxLat = lats.max(), let minLat = lats.min(),
              let maxLon = lons.max(), let minLon = lons.min() else {
            return MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
        }
        let latDelta = max((maxLat - minLat) / 5, 0.02)
        let lonDelta = max((maxLon - minLon) / 5, 0.02)
        return MKCoordinateSpan(latitudeDelta: latDelta, longitudeDelta: lonDelta)
    }

    private func followPosition() {
        guard let vp = virtualPosition else { return }
        let center = CLLocationCoordinate2D(latitude: vp.latitude, longitude: vp.longitude)
        withAnimation(.easeInOut(duration: 0.5)) {
            cameraPosition = .region(MKCoordinateRegion(center: center, span: followSpan))
        }
    }

    /// 整条线路全景：大地图的初始视角。只在首次取景（或坐标晚到后补一次）时生效，
    /// 之后用户手动挪过地图就不再抢相机。
    private func frameWholeRoute() {
        guard !hasFramedRoute, validCoordinates != nil else { return }
        hasFramedRoute = true
        guard !cameraPosition.positionedByUser, !isFollowing, selectedNodeIndex == nil else { return }
        cameraPosition = .rect(fitRect)
    }

    // MARK: - 视图

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                mapContent(nodeInfoHeight: max(64, min(200, geometry.size.height * 0.4)))
            }
            .inVisiblePane()
            .navigationTitle(routeName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .pagePinnedAction) {
                    Button { dismiss() } label: {
                        Label("完成", systemImage: "checkmark")
                    }
                }
            }
        }
        .presentationDragIndicator(.visible)
        .presentationDetents([.large])
    }

    private func mapContent(nodeInfoHeight: CGFloat) -> some View {
        ZStack(alignment: .bottomTrailing) {
            MapReader { proxy in
                Map(position: $cameraPosition) {
                    if let pending = pendingPolyline {
                        MapPolyline(coordinates: pending)
                            .stroke(
                                Color.themeSecondaryText.opacity(0.45),
                                style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [7, 6])
                            )
                    }
                    if let current = currentPolyline {
                        MapPolyline(coordinates: current)
                            .stroke(
                                Color.themeAccent,
                                style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round, dash: [6, 5])
                            )
                    }
                    if let done = donePolyline {
                        MapPolyline(coordinates: done)
                            .stroke(
                                Color.themeAccent.opacity(0.18),
                                style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round)
                            )
                        MapPolyline(coordinates: done)
                            .stroke(
                                Color.themeAccent,
                                style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)
                            )
                    }
                    if let vp = virtualPosition {
                        Annotation("", coordinate: CLLocationCoordinate2D(latitude: vp.latitude, longitude: vp.longitude)) {
                            VirtualPositionMarker(heading: headingDegrees, isAnimated: !reduceMotion)
                        }
                    }
                    // 伙伴标记（画在节点标记之前，保证节点标签仍在最上层）
                    if let companion, let cp = companionPosition {
                        Annotation("", coordinate: CLLocationCoordinate2D(latitude: cp.latitude, longitude: cp.longitude)) {
                            CompanionMarker(
                                companion: companion,
                                mood: companionMood,
                                isAhead: companionDistance > doneDistance,
                                size: 36
                            )
                            .offset(x: companionMarkerOffset.width, y: companionMarkerOffset.height)
                        }
                    }
                    // 身份用序列位置而非节点 id：环线首尾同节点（id 相同）时以 id 作 ForEach 身份会渲染异常。
                    ForEach(Array(nodeAnnotations.enumerated()), id: \.offset) { _, item in
                        Annotation(
                            item.node.name,
                            coordinate: item.coordinate,
                            anchor: item.node.status == .current ? .bottom : .center
                        ) {
                            RouteNodeMarker(
                                node: item.node,
                                isStart: item.isStart,
                                isEnd: item.isEnd,
                                isSelected: selectedNodeIndex == item.index,
                                isAnimated: !reduceMotion,
                                size: .regular
                            )
                            .opacity(selectedNodeIndex == nil || selectedNodeIndex == item.index ? 1 : 0.55)
                        }
                    }
                }
                .onTapGesture { location in
                    handleTap(at: location, in: proxy)
                }
            }
            .onAppear {
                frameWholeRoute()
            }
            // 线路坐标晚到（刚切线路就点开）时补一次全景，别把默认相机留在屏幕上。
            .onChange(of: validCoordinates?.count) { _, _ in
                frameWholeRoute()
            }
            .onChange(of: doneDistance) { _, _ in
                if isFollowing { followPosition() }
            }
            .onChange(of: cameraPosition.positionedByUser) { _, positionedByUser in
                if positionedByUser { isFollowing = false }
            }

            followButton
        }
        .safeAreaInset(edge: .top) {
            infoBar
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                if let index = selectedNodeIndex, let selected = selectedNode {
                    ViewThatFits(in: .vertical) {
                        nodeInfoCard(selected, index: index)
                        ScrollView { nodeInfoCard(selected, index: index) }
                    }
                    .frame(maxHeight: nodeInfoHeight)
                    .padding(.bottom, 8)
                }
                nodeStrip
            }
        }
    }

    // MARK: 顶部信息条

    private var infoBar: some View {
        HStack(spacing: 10) {
            Text("全程 \(Formatters.kilometersRounded(totalDistance)) km")
                .font(.footnote)
                .foregroundStyle(Color.themeSecondaryText)
            Spacer(minLength: 4)
            Text("\(Formatters.percentText(overallPercent))%")
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Color.themeAccent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    // MARK: 跟随按钮

    private var followButton: some View {
        Button {
            isFollowing.toggle()
            if isFollowing { followPosition() }
        } label: {
            Image(systemName: isFollowing ? "location.fill" : "location")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.themeAccent)
                .frame(width: 44, height: 44)
                .background(Color.themeCard)
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.12), radius: 8, x: 0, y: 3)
        }
        .buttonStyle(.plain)
        .padding(16)
        .accessibilityLabel(isFollowing ? "关闭视角跟随" : "开启视角跟随")
    }

    // MARK: 交互

    /// 统一点击：命中节点（屏幕距离阈值内）则选中，否则取消选中。
    private func handleTap(at location: CGPoint, in proxy: MapProxy) {
        var best: NodeAnnotationItem?
        var bestDistance: CGFloat = 32
        for item in nodeAnnotations {
            guard let screen = proxy.convert(item.coordinate, to: .local) else { continue }
            let dx = screen.x - location.x
            let dy = screen.y - location.y
            let distance = sqrt(dx * dx + dy * dy)
            if distance < bestDistance {
                bestDistance = distance
                best = item
            }
        }
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedNodeIndex = best?.index
        }
    }

    /// 节点条点击：选中并居中该节点。
    private func selectNode(at index: Int) {
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedNodeIndex = index
        }
        if let item = nodeAnnotations.first(where: { $0.index == index }) {
            isFollowing = false
            withAnimation(.easeInOut(duration: 0.5)) {
                cameraPosition = .region(MKCoordinateRegion(center: item.coordinate, span: followSpan))
            }
        }
    }

    // MARK: 底部横向节点条

    private var nodeStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // 身份用序列位置而非节点 id：环线首尾同节点时 id 重复会导致 chip 渲染异常。
                ForEach(Array(nodes.enumerated()), id: \.offset) { index, node in
                    nodeChip(node, index: index)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(.ultraThinMaterial)
    }

    private func nodeChip(_ node: NodeDisplayItem, index: Int) -> some View {
        let isSelected = selectedNodeIndex == index
        return Button {
            selectNode(at: index)
        } label: {
            HStack(spacing: 5) {
                Text(node.emoji.isEmpty ? "·" : node.emoji)
                    .font(.system(size: 14))
                Text(node.name)
                    .font(.caption.weight(isSelected ? .bold : .regular))
                    .foregroundStyle(Color.themePrimaryText)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(isSelected ? Color.themeAccent.opacity(0.14) : Color.themeTrack.opacity(0.7))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(isSelected ? Color.themeAccent : .clear, lineWidth: 1))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(node.name)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: 节点信息卡

    private func nodeInfoCard(_ node: NodeDisplayItem, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(node.emoji.isEmpty ? node.name : "\(node.emoji) \(node.name)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.themePrimaryText)
                    Text("\(Formatters.kilometersRounded(node.distanceFromStart)) km")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Color.themeSecondaryText)
                }
                Spacer(minLength: 4)
                Button {
                    selectedNodeIndex = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.themeSecondaryText)
                        .frame(width: 26, height: 26)
                        .background(Color.themeTrack)
                        .clipShape(Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭节点信息")
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { nodeDistanceLabels(for: node, index: index) }
                VStack(alignment: .leading, spacing: 4) { nodeDistanceLabels(for: node, index: index) }
            }
            .font(.caption)
            .foregroundStyle(Color.themePrimaryText.opacity(0.6))
            if !node.nodeDescription.isEmpty {
                Text(node.nodeDescription)
                    .font(.footnote)
                    .foregroundStyle(Color.themePrimaryText.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        .shadow(color: .black.opacity(0.08), radius: 12, x: 0, y: 4)
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func nodeDistanceLabels(for node: NodeDisplayItem, index: Int) -> some View {
        Label(remainingText(for: node), systemImage: "point.topleft.down.curvedto.point.bottomright.up")
        Label(segmentText(at: index), systemImage: "arrow.right")
    }

    private func remainingText(for node: NodeDisplayItem) -> String {
        if node.distanceFromStart <= doneDistance {
            return "已到达"
        }
        return "还差 \(Formatters.kilometersRounded(node.distanceFromStart - doneDistance)) km"
    }

    /// 该节点所在路段长度，按序列位置计算。
    /// 环线首尾为同一节点实体（id 相同），用 firstIndex(按 id) 会把终点误判为起点，必须按索引取。
    private func segmentText(at index: Int) -> String {
        guard index + 1 < nodeDistances.count else {
            return "已是终点"
        }
        let length = nodeDistances[index + 1] - nodeDistances[index]
        return "本段 \(Formatters.kilometersRounded(length)) km"
    }
}
