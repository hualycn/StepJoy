//
//  MapRouteCard.swift
//  StepJoy
//
//  职责：主屏地图卡。展示线路分段折线（未走灰虚线 / 已走主题色实线）+ 虚拟位置（脉冲 + 方向）
//       + 关键节点标记（起点 / 上一站 / 下一站 / 终点）+ 伙伴标记，支持视角跟随开关与全屏入口。
//       初始视角把我与伙伴的位置框进主视野（全屏大地图才用整条线路全景）。
//       标题区展示节点点亮进度与线型图例。线路名与整体进度由当前旅程卡片展示。
//       视觉与主屏白卡一致（panel + 圆角 + 极淡投影）。
//  依赖：Theme、Formatters、NodeDisplayItem、RouteNodeMarker、VirtualPositionMarker、CompanionMarker。
//  被谁使用：RouteTab（原 MainScreen）。
//
//  隐私：地图仅渲染线路与虚拟位置（公开线路坐标），App 不读取定位、不上传用户数据。
//

import SwiftUI
import MapKit

struct MapRouteCard: View {
    /// 线路唯一标识：主屏卡片常驻，切换线路不会重新 onAppear，须据此重置相机视角。
    let routeID: UUID
    let doneDistance: Double
    let coordinates: [(latitude: Double?, longitude: Double?)]
    let nodeDistances: [Double]
    let nodes: [NodeDisplayItem]
    let virtualPosition: (latitude: Double, longitude: Double)?
    /// 伙伴（nil 表示未启用伙伴功能）
    let companion: Companion?
    /// 伙伴在地图上的坐标（nil 表示伙伴尚未开始行进）
    let companionPosition: (latitude: Double, longitude: Double)?
    /// 伙伴已行进距离（米），用于判断领先/落后
    let companionDistance: Double
    /// 伙伴心情
    let companionMood: CompanionMood
    /// 节点点亮进度文案（如 "已点亮 3/8 个节点"），空字符串则不展示
    var nodeProgressText: String = ""
    let onOpenFullScreen: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageMetrics) private var pageMetrics
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var isFollowing = true
    /// 上一次自动取景覆盖的范围（含边距）与对应线路；
    /// 相机只在这里记录的范围"不够用"时重取，避免每走几步就微调缩放（地图看起来在呼吸）。
    @State private var framedRect: MKMapRect?
    @State private var framedRouteID: UUID?

    private var mapHeight: CGFloat {
        min(320, max(176, (pageMetrics.contentWidth - 32) * 0.6))
    }

    // MARK: - 坐标派生

    /// 全部节点均有坐标时才返回折线点（否则降级为占位提示）。
    private var validCoordinates: [CLLocationCoordinate2D]? {
        let all = coordinates.compactMap { pair -> CLLocationCoordinate2D? in
            guard let lat = pair.latitude, let lon = pair.longitude else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        return all.count == coordinates.count && all.count >= 2 ? all : nil
    }

    /// 已走折线：所有已到达节点 + 虚拟位置（若不在节点上）。
    private var doneCoordinates: [CLLocationCoordinate2D]? {
        guard let all = validCoordinates else { return nil }
        var result: [CLLocationCoordinate2D] = []
        for (index, coord) in all.enumerated() where index < nodeDistances.count && nodeDistances[index] <= doneDistance {
            result.append(coord)
        }
        if let vp = virtualPosition, let last = result.last {
            let vpCoord = CLLocationCoordinate2D(latitude: vp.latitude, longitude: vp.longitude)
            if abs(last.latitude - vpCoord.latitude) > 0.0000001 || abs(last.longitude - vpCoord.longitude) > 0.0000001 {
                result.append(vpCoord)
            }
        }
        return result.count >= 2 ? result : nil
    }

    /// 未走折线：虚拟位置 + 所有未到达节点。
    private var pendingCoordinates: [CLLocationCoordinate2D]? {
        guard let all = validCoordinates else { return nil }
        var result: [CLLocationCoordinate2D] = []
        if let vp = virtualPosition {
            result.append(CLLocationCoordinate2D(latitude: vp.latitude, longitude: vp.longitude))
        }
        for (index, coord) in all.enumerated() where index < nodeDistances.count && nodeDistances[index] > doneDistance {
            result.append(coord)
        }
        return result.count >= 2 ? result : nil
    }

    /// 关键节点（起点 / 上一个已到达节点 / 下一个目标节点 / 终点），按“序列位置”去重。
    /// 环线首尾为同一节点实体（同一 id）时，按 id 去重会误删终点，因此必须按索引去重；
    /// 去重后的 ForEach 身份也用索引，避免同一 id 重复导致的渲染异常。
    private struct KeyNodeItem: Identifiable {
        let index: Int
        let node: NodeDisplayItem
        var id: Int { index }
    }

    private var keyNodeItems: [KeyNodeItem] {
        RouteDisplayBuilder.keyNodeIndexes(statuses: nodes.map(\.status))
            .compactMap { index in
                nodes.indices.contains(index) ? KeyNodeItem(index: index, node: nodes[index]) : nil
            }
    }

    /// 节点坐标（按节点在序列中的位置取，环线首尾同节点时不可按 id 查找）。
    private func coordinate(at index: Int) -> CLLocationCoordinate2D? {
        guard nodes.indices.contains(index), index < coordinates.count,
              let lat = coordinates[index].latitude,
              let lon = coordinates[index].longitude else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    private func isStart(index: Int) -> Bool { index == 0 }
    private func isEnd(index: Int) -> Bool { index == nodes.count - 1 }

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

    /// 虚拟位置行进方向（度，正北 0 顺时针）。
    private var headingDegrees: Double? {
        guard virtualPosition != nil, let all = validCoordinates else { return nil }
        var index = 0
        while index < nodeDistances.count - 1 && nodeDistances[index + 1] <= doneDistance {
            index += 1
        }
        guard index + 1 < all.count else { return nil }
        let a = all[index]
        let b = all[index + 1]
        return atan2(b.longitude - a.longitude, b.latitude - a.latitude) * 180 / .pi
    }

    /// 可见范围下限：约 0.02°（≈2km，与跟随视角的跨度下限同量级）。
    /// 坐标几乎重合（单点线路 / 两人并驾齐驱）时用它撑开，
    /// 既避免零尺寸矩形让地图不可用，也避免卡片被放大到只剩一块空白地形。
    private static let minimumVisibleSpan = MKMapSize.world.width * (0.02 / 360)

    /// 把过小的矩形撑到最小可见范围：只补不足的那一边，另一边的跨度保持不变。
    private static func expandedToMinimumSpan(_ rect: MKMapRect) -> MKMapRect {
        let width = max(rect.width, minimumVisibleSpan)
        let height = max(rect.height, minimumVisibleSpan)
        guard width != rect.width || height != rect.height else { return rect }
        return MKMapRect(
            x: rect.midX - width / 2,
            y: rect.midY - height / 2,
            width: width,
            height: height
        )
    }

    /// 一组坐标的外接矩形。
    private static func boundingRect(_ coordinates: [CLLocationCoordinate2D]) -> MKMapRect {
        var rect = MKMapRect.null
        for coord in coordinates {
            let point = MKMapPoint(coord)
            let unit = MKMapRect(x: point.x, y: point.y, width: 0, height: 0)
            rect = rect.isNull ? unit : rect.union(unit)
        }
        return rect
    }

    /// 我与伙伴位置的外接矩形（不含边距）。nil 表示当前一个位置都拿不到。
    private var markerBox: MKMapRect? {
        var coordinates: [CLLocationCoordinate2D] = []
        if let vp = virtualPosition {
            coordinates.append(CLLocationCoordinate2D(latitude: vp.latitude, longitude: vp.longitude))
        }
        if let cp = companionPosition {
            coordinates.append(CLLocationCoordinate2D(latitude: cp.latitude, longitude: cp.longitude))
        }
        guard !coordinates.isEmpty else { return nil }
        return Self.expandedToMinimumSpan(Self.boundingRect(coordinates))
    }

    /// 自动取景：把外接矩形扩出边距后作为相机范围。
    /// 边距给足 60%，两个标记才会落在画面约 1/4 与 3/4 处，而不是贴着边缘——
    /// 地图标注自身还有名字胶囊、光环等外廓，贴边就会被裁掉。
    private static func focused(_ box: MKMapRect) -> MKMapRect {
        box.insetBy(dx: -box.width * 0.6, dy: -box.height * 0.6)
    }

    /// 整条线路的包围矩形（带边距），作为取不到"我 / 伙伴"位置时的兜底视角。
    private var fitRect: MKMapRect {
        guard let coords = validCoordinates else { return MKMapRect.null }
        let rect = Self.expandedToMinimumSpan(Self.boundingRect(coords))
        return rect.insetBy(dx: -rect.width * 0.2, dy: -rect.height * 0.2)
    }

    /// 取景输入：线路 + 两个标记的位置。任一变化都要重新判断相机是否还合适。
    private struct FocusInput: Equatable {
        let routeID: UUID
        let userLatitude: Double?
        let userLongitude: Double?
        let companionLatitude: Double?
        let companionLongitude: Double?
    }

    private var focusInput: FocusInput {
        FocusInput(
            routeID: routeID,
            userLatitude: virtualPosition?.latitude,
            userLongitude: virtualPosition?.longitude,
            companionLatitude: companionPosition?.latitude,
            companionLongitude: companionPosition?.longitude
        )
    }

    /// 自动取景：初始视角、切线路、位置迟到、两人走散都走这一条路径。
    /// 相机不再只在 onAppear 打一枪——位置是异步到达的，只设一次就会出现
    /// "按旧位置取景、标记随后跑到画面外/贴边"的错位。
    /// 跟随关闭时只响应切线路，其余情况不再动相机（用户手动拖过就尊重手动视角）。
    private func frameMarkersIfNeeded(animated: Bool) {
        let routeChanged = framedRouteID != routeID
        if routeChanged {
            framedRouteID = routeID
            framedRect = nil
            isFollowing = true
        } else if !isFollowing {
            return
        }
        guard let box = markerBox else {
            // 还没有任何位置：先看整条线路，位置到位后会自动聚焦到两个标记。
            cameraPosition = .rect(fitRect)
            return
        }
        if !routeChanged, let framed = framedRect {
            // 两个标记都还在上次取景范围的中部 64% 内就不动相机，
            // 免得每走几步就微调一次缩放（地图看起来在"呼吸"）。
            let comfort = framed.insetBy(dx: framed.width * 0.18, dy: framed.height * 0.18)
            if comfort.contains(box) { return }
        }
        let rect = Self.focused(box)
        framedRect = rect
        if animated {
            withAnimation(.easeInOut(duration: 0.5)) { cameraPosition = .rect(rect) }
        } else {
            cameraPosition = .rect(rect)
        }
    }

    // MARK: - 视图

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if validCoordinates != nil {
                mapArea
            } else {
                placeholder
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 2)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("线路地图")
                    .font(.themeSectionTitle)
                    .foregroundStyle(Color.themePrimaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button(action: onOpenFullScreen) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.themeSecondaryText)
                        .frame(width: 30, height: 30)
                        .background(Color.themeTrack)
                        .clipShape(Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("全屏查看地图")
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { mapDetails }
                VStack(alignment: .leading, spacing: 6) { mapDetails }
            }
            .font(.themeCaption)
            .foregroundStyle(Color.themeSecondaryText)
        }
    }

    @ViewBuilder
    private var mapDetails: some View {
        if !nodeProgressText.isEmpty {
            Text(nodeProgressText).foregroundStyle(Color.themeAccentText)
        }
        HStack(spacing: 10) {
            legend(color: Color.themeAccent, label: "已走", isDashed: false)
            legend(color: Color.themeSecondaryText.opacity(0.5), label: "未走", isDashed: true)
        }
    }

    /// 线型图例：让"实线走了 / 虚线没走"的编码显式可见。
    private func legend(color: Color, label: String, isDashed: Bool) -> some View {
        HStack(spacing: 4) {
            DashedLegendLine()
                .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: isDashed ? [3, 3] : []))
                .frame(width: 16, height: 2.5)
            Text(label)
        }
    }

    private var mapArea: some View {
        ZStack(alignment: .bottomTrailing) {
            Map(position: $cameraPosition) {
                if let pending = pendingCoordinates {
                    MapPolyline(coordinates: pending)
                        .stroke(
                            Color.themeSecondaryText.opacity(0.45),
                            style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round, dash: [7, 6])
                        )
                }
                if let done = doneCoordinates {
                    MapPolyline(coordinates: done)
                        .stroke(
                            Color.themeAccent.opacity(0.16),
                            style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round)
                        )
                    MapPolyline(coordinates: done)
                        .stroke(
                            Color.themeAccent,
                            style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)
                        )
                }
                if let vp = virtualPosition {
                    Annotation("", coordinate: CLLocationCoordinate2D(latitude: vp.latitude, longitude: vp.longitude)) {
                        VirtualPositionMarker(heading: headingDegrees, isAnimated: !reduceMotion, compact: true)
                    }
                }
                // 伙伴标记
                if let companion = companion, let cp = companionPosition {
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
                ForEach(keyNodeItems) { item in
                    if let coord = coordinate(at: item.index) {
                        Annotation(
                            item.node.name,
                            coordinate: coord,
                            anchor: item.node.status == .current ? .bottom : .center
                        ) {
                            RouteNodeMarker(
                                node: item.node,
                                isStart: isStart(index: item.index),
                                isEnd: isEnd(index: item.index),
                                isAnimated: !reduceMotion,
                                size: .compact
                            )
                        }
                    }
                }
            }
            .frame(height: mapHeight)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("线路地图，\(nodeProgressText)。实线为已走路段，虚线为未走路段")
            .onAppear {
                frameMarkersIfNeeded(animated: false)
            }
            .onChange(of: focusInput) { _, _ in
                frameMarkersIfNeeded(animated: true)
            }
            .onChange(of: cameraPosition.positionedByUser) { _, positionedByUser in
                if positionedByUser { isFollowing = false }
            }

            Button {
                isFollowing.toggle()
                if isFollowing {
                    framedRect = nil
                    frameMarkersIfNeeded(animated: true)
                }
            } label: {
                Image(systemName: isFollowing ? "location.fill" : "location")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.themeAccent)
                    .frame(width: 34, height: 34)
                    .background(Color.themeCard)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 2)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(10)
            .accessibilityLabel(isFollowing ? "关闭视角跟随" : "开启视角跟随")
        }
    }

    private var placeholder: some View {
        VStack(spacing: 6) {
            Image(systemName: "map")
                .font(.system(size: 22))
                .foregroundStyle(Color.themeSecondaryText.opacity(0.6))
            Text("此线路暂无坐标，地图暂不可用")
                .font(.caption)
                .foregroundStyle(Color.themeSecondaryText)
        }
        .frame(maxWidth: .infinity)
        .frame(height: mapHeight)
        .background(Color.themeTrack.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
    }
}

/// 图例用短线（配合 StrokeStyle 的 dash 表达实线/虚线）。
private struct DashedLegendLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

#Preview {
    MapRouteCard(
        routeID: UUID(),
        doneDistance: 12000,
        coordinates: [
            (30.600, 114.300), (30.615, 114.335), (30.585, 114.370),
            (30.555, 114.345), (30.570, 114.310),
        ],
        nodeDistances: [0, 12000, 28000, 45000, 60000],
        nodes: [
            NodeDisplayItem(id: UUID(), name: "起点码头", emoji: "⛵️", nodeDescription: "", distanceFromStart: 0, status: .completed),
            NodeDisplayItem(id: UUID(), name: "湖心岛", emoji: "🏝️", nodeDescription: "", distanceFromStart: 12000, status: .completed),
            NodeDisplayItem(id: UUID(), name: "望湖亭", emoji: "⛩️", nodeDescription: "", distanceFromStart: 28000, status: .current),
            NodeDisplayItem(id: UUID(), name: "芦苇荡", emoji: "🌾", nodeDescription: "", distanceFromStart: 45000, status: .upcoming),
            NodeDisplayItem(id: UUID(), name: "终点码头", emoji: "🏁", nodeDescription: "", distanceFromStart: 60000, status: .finish),
        ],
        virtualPosition: (30.615, 114.335),
        companion: nil,
        companionPosition: nil,
        companionDistance: 0,
        companionMood: .neutral,
        onOpenFullScreen: {}
    )
    .padding(18)
    .background(Color.themeBackground)
}
