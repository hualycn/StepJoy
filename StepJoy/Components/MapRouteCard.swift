//
//  MapRouteCard.swift
//  StepJoy
//
//  职责：主屏地图卡。展示线路分段折线（未走灰虚线 / 已走主题色实线）+ 虚拟位置（脉冲 + 方向）
//       + 关键节点标记（起点 / 上一站 / 下一站 / 终点）+ 伙伴标记，支持视角跟随开关与全屏入口。
//       标题区只负责"这条线走到哪了"（线路名 + 节点点亮进度 + 线型图例），
//       里程与百分比由线路页顶部数据卡统一承载，避免同一数字重复出现。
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
    let routeName: String
    let doneDistance: Double
    let totalDistance: Double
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
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var isFollowing = true
    /// 线路切换帧标志：切换瞬间 doneDistance 也会变化，需跳过该帧的视角跟随，避免覆盖全景视角。
    @State private var isRouteSwitching = false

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

    /// 整条线路的包围矩形（带边距），用于初始视角 fit。
    private var fitRect: MKMapRect {
        guard let coords = validCoordinates else { return MKMapRect.null }
        var rect = MKMapRect.null
        for coord in coords {
            let point = MKMapPoint(coord)
            let unit = MKMapRect(x: point.x, y: point.y, width: 0, height: 0)
            rect = rect.isNull ? unit : rect.union(unit)
        }
        return rect.insetBy(dx: -rect.width * 0.2, dy: -rect.height * 0.2)
    }

    /// 跟随视角的跨度：线路总跨度的 1/5，下限 0.02°（约 2km），保证看到邻近节点。
    private var followSpan: MKCoordinateSpan {
        guard let coords = validCoordinates else {
            return MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
        }
        let lats = coords.map(\.latitude)
        let lons = coords.map(\.longitude)
        let latDelta = max((lats.max()! - lats.min()!) / 5, 0.02)
        let lonDelta = max((lons.max()! - lons.min()!) / 5, 0.02)
        return MKCoordinateSpan(latitudeDelta: latDelta, longitudeDelta: lonDelta)
    }

    private func followPosition() {
        guard let vp = virtualPosition else { return }
        let center = CLLocationCoordinate2D(latitude: vp.latitude, longitude: vp.longitude)
        withAnimation(.easeInOut(duration: 0.5)) {
            cameraPosition = .region(MKCoordinateRegion(center: center, span: followSpan))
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
        .background(Theme.Colors.panel)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 2)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(routeName)
                    .font(.themeSectionTitle)
                    .foregroundStyle(Theme.Colors.ink)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button(action: onOpenFullScreen) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.Colors.inkSoft)
                        .frame(width: 30, height: 30)
                        .background(Theme.Colors.track)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("全屏查看地图")
            }

            HStack(spacing: 10) {
                if !nodeProgressText.isEmpty {
                    Text(nodeProgressText)
                        .foregroundStyle(Theme.Colors.accentText)
                }
                legend(color: Theme.Colors.accent, label: "已走", isDashed: false)
                legend(color: Theme.Colors.inkSoft.opacity(0.5), label: "未走", isDashed: true)
                Spacer(minLength: 0)
            }
            .font(.themeCaption)
            .foregroundStyle(Theme.Colors.inkSoft)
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
                            Theme.Colors.inkSoft.opacity(0.45),
                            style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round, dash: [7, 6])
                        )
                }
                if let done = doneCoordinates {
                    MapPolyline(coordinates: done)
                        .stroke(
                            Theme.Colors.accent.opacity(0.16),
                            style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round)
                        )
                    MapPolyline(coordinates: done)
                        .stroke(
                            Theme.Colors.accent,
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
            .frame(height: 200)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("线路地图，\(nodeProgressText)。实线为已走路段，虚线为未走路段")
            .onAppear {
                cameraPosition = .rect(fitRect)
            }
            .onChange(of: routeID) { _, _ in
                // 切换线路：相机仍停留在旧线路区域，重置为整条新线路的 fit 视角并恢复跟随；
                // 该帧内 doneDistance 的变化不应再触发跟随，以免覆盖全景视角。
                isRouteSwitching = true
                isFollowing = true
                cameraPosition = .rect(fitRect)
                DispatchQueue.main.async {
                    isRouteSwitching = false
                }
            }
            .onChange(of: doneDistance) { _, _ in
                guard !isRouteSwitching else { return }
                if isFollowing { followPosition() }
            }

            Button {
                isFollowing.toggle()
                if isFollowing { followPosition() }
            } label: {
                Image(systemName: isFollowing ? "location.fill" : "location")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.Colors.accent)
                    .frame(width: 34, height: 34)
                    .background(Theme.Colors.panel)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 2)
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
                .foregroundStyle(Theme.Colors.inkSoft.opacity(0.6))
            Text("此线路暂无坐标，地图暂不可用")
                .font(.caption)
                .foregroundStyle(Theme.Colors.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 200)
        .background(Theme.Colors.track.opacity(0.5))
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
        routeName: "环湖漫游",
        doneDistance: 12000,
        totalDistance: 60000,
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
    .background(Theme.Colors.background)
}
