import SwiftData
import SwiftUI

/// 将每条线路的经纬度投影到局部平面。计算只使用内置坐标，不读取用户位置。
struct FootprintPath {
    let points: [CGPoint]
    let distances: [Double]
    init(stops: [RouteSegment], size: CGSize) {
        distances = stops.map(\.distanceFromStart)
        let coordinates = stops.compactMap { stop -> CGPoint? in
            guard let lat = stop.node.latitude, let lon = stop.node.longitude else { return nil }
            return CGPoint(x: lon, y: -lat)
        }
        guard coordinates.count == stops.count, let first = coordinates.first else {
            points = []
            return
        }
        let factor = cos(first.y * .pi / 180)
        let xs = coordinates.map { $0.x * factor }
        let ys = coordinates.map(\.y)
        let minX = xs.min() ?? 0
        let minY = ys.min() ?? 0
        let width = (xs.max() ?? minX) - minX
        let height = (ys.max() ?? minY) - minY
        let horizontalInset = min(30, size.width / 5)
        let verticalInset = min(32, size.height / 5)
        let scale = min(
            (size.width - 2 * horizontalInset) / max(width, 0.000001),
            (size.height - 2 * verticalInset) / max(height, 0.000001))
        points = zip(xs, ys).map { x, y in
            CGPoint(
                x: size.width / 2 + (x - minX - width / 2) * scale,
                y: size.height / 2 + (y - minY - height / 2) * scale)
        }
    }

    func position(at meters: Double) -> CGPoint? {
        guard let index = distances.firstIndex(where: { $0 > meters }) else { return points.last }
        guard index > 0, index < points.count else { return points.first }
        let progress = (meters - distances[index - 1]) / max(0.001, distances[index] - distances[index - 1])
        let a = points[index - 1]
        let b = points[index]
        return CGPoint(x: a.x + (b.x - a.x) * progress, y: a.y + (b.y - a.y) * progress)
    }
}

struct FootprintView: View {
    @Query(sort: \Route.name) private var routes: [Route]
    @Query private var states: [AppState]
    @Query private var progress: [RouteProgress]
    @Query private var entries: [TravelEntry]
    @State private var selected: UUID?
    @State private var focus: Int?

    var body: some View {
        let current = states.first?.currentRoute
        let route = routes.first { $0.id == selected } ?? current ?? routes.first
        ScrollViewReader { reader in
            AdaptivePage {
                if let route {
                    let stops = route.segments.sorted { $0.order < $1.order }
                    let distance = progress.first { $0.route.id == route.id }?.totalDistance ?? 0
                    let selectStop: (Int) -> Void = { index in
                        focus = index
                        reader.scrollTo("landmarks", anchor: .top)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        Menu {
                            ForEach(routes, id: \.id) { item in
                                Button(item.name + (item.id == current?.id ? " · 当前" : "")) {
                                    selected = item.id
                                    focus = nil
                                }
                            }
                        } label: {
                            HStack {
                                Text(route.name).font(.themeSectionTitle).multilineTextAlignment(.leading)
                                Image(systemName: "chevron.down.circle")
                            }
                        }
                        Text(
                            "虚拟旅行 · \(Formatters.distance(min(distance,route.totalDistance))) / \(Formatters.distance(route.totalDistance))"
                        )
                        .font(.themeFootnote).foregroundStyle(.secondary)
                        FootprintCanvas(stops: stops, meters: distance, focus: focus, selectStop: selectStop)
                        ViewThatFits(in: .horizontal) {
                            HStack { legend }
                            VStack(alignment: .leading, spacing: 6) { legend }
                        }
                        .font(.themeFootnote)
                    }.frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 14) {
                        if let focus, stops.indices.contains(focus) {
                            let stop = stops[focus]
                            VStack(alignment: .leading, spacing: 6) {
                                Text(stop.node.name).font(.themeSectionTitle)
                                Text(stop.displayDescription ?? stop.node.nodeDescription).font(.themeBody)
                                let related = entries.filter { !$0.isAward && $0.place == stop.node.name }
                                ForEach(related.prefix(3), id: \.key) { entry in
                                    NavigationLink {
                                        JournalDetail(entry: entry)
                                    } label: {
                                        Label(
                                            entry.art.isStamp ? "查看印章 · " + entry.title : entry.day + " 明信片",
                                            systemImage: entry.art.isStamp ? "seal" : "envelope")
                                    }.font(.themeFootnote)
                                }
                            }.padding().frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.themeCardWarm, in: RoundedRectangle(cornerRadius: 14))
                        }
                        Text("沿途地点").font(.themeSectionTitle)
                        ForEach(Array(stops.enumerated()), id: \.element.id) { index, stop in
                            Button {
                                selectStop(index)
                            } label: {
                                HStack {
                                    Image(
                                        systemName: distance >= stop.distanceFromStart
                                            ? "checkmark.circle.fill" : "circle"
                                    )
                                    .foregroundStyle(
                                        distance >= stop.distanceFromStart ? Color.themeLeadGreen : .secondary)
                                    Text(stop.node.name).multilineTextAlignment(.leading).foregroundStyle(.primary)
                                    Spacer()
                                    Text(Formatters.distance(stop.distanceFromStart)).foregroundStyle(.secondary)
                                }.padding(.vertical, 6).frame(minHeight: 44).font(.themeBody)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id("landmarks")
                    .pageColumn(.secondary)
                }
            }
        }.navigationTitle("足迹地图").navigationBarTitleDisplayMode(.inline).background(Color.themeBackground)
    }

    @ViewBuilder private var legend: some View {
        Label("已走过", systemImage: "circle.fill").foregroundStyle(Color.themeLeadGreen)
        Label("当前位置", systemImage: "location.circle.fill").foregroundStyle(Color.themeAccentText)
        Label("待抵达", systemImage: "circle").foregroundStyle(.secondary)
    }
}

private struct FootprintCanvas: View {
    let stops: [RouteSegment]
    let meters: Double
    let focus: Int?
    let selectStop: (Int) -> Void
    @Environment(\.pageMetrics) private var pageMetrics

    var body: some View {
        let preferredHeight = min(480, max(160, pageMetrics.contentWidth * 0.7))
        let height = min(preferredHeight, max(120, pageMetrics.viewportHeight * 0.8))
        GeometryReader { geo in
            let path = FootprintPath(stops: stops, size: geo.size)
            if path.points.isEmpty {
                ContentUnavailableView("这条线路暂无坐标", systemImage: "map")
            } else {
                Canvas { ctx, size in
                    var grid = Path()
                    for x in stride(from: CGFloat(0), to: size.width, by: 32) {
                        grid.move(to: CGPoint(x: x, y: 0))
                        grid.addLine(to: CGPoint(x: x, y: size.height))
                    }
                    for y in stride(from: CGFloat(0), to: size.height, by: 32) {
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    ctx.stroke(grid, with: .color(.teal.opacity(0.12)), lineWidth: 0.8)
                    var full = Path()
                    full.addLines(path.points)
                    ctx.stroke(
                        full, with: .color(.secondary.opacity(0.7)),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [4, 7]))
                    guard let location = path.position(at: meters) else { return }
                    var visited = Path()
                    let count = path.distances.prefix { $0 <= meters }.count
                    visited.addLines(Array(path.points.prefix(count)) + [location])
                    ctx.stroke(
                        visited, with: .color(Color.themeLeadGreen),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    func dot(_ p: CGPoint, _ radius: CGFloat, _ color: Color) {
                        let rect = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
                        ctx.fill(Path(ellipseIn: rect), with: .color(color))
                    }
                    for (i, p) in path.points.enumerated() {
                        if focus == i { dot(p, 14, .orange.opacity(0.45)) }
                        dot(p, 6, i < count ? Color.themeLeadGreen : .gray)
                        dot(p, 3, .white)
                    }
                    dot(location, 15, Color.themeAccentFill.opacity(0.25))
                    dot(location, 9, .white)
                    dot(location, 7, Color.themeAccentFill)
                    for index in Set([0, path.points.count - 1]) {
                        let p = path.points[index]
                        let label = index == 0 ? "起" : "终"
                        ctx.draw(
                            Text(label).font(.caption.bold()),
                            at: CGPoint(x: p.x, y: p.y + (index == 0 ? 18 : -18)))
                    }
                }
                .overlay(alignment: .topTrailing) {
                    Label("北", systemImage: "location.north.fill").font(.caption2).foregroundStyle(.secondary)
                        .padding(10)
                }
                .contentShape(Rectangle())
                .onTapGesture { location in
                    func distance(_ p: CGPoint) -> Double { hypot(p.x - location.x, p.y - location.y) }
                    if let nearest = path.points.indices.min(by: { distance(path.points[$0]) < distance(path.points[$1]) }) {
                        selectStop(nearest)
                    }
                }
            }
        }.frame(height: height).background(Color.teal.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
            .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}
