// 管理当前线路、位置和全部线路的进度摘要。
// 依赖进度存储、线路提供者和进度计算器。
// 同步或选线提交成功后刷新展示状态。

import Foundation
import Observation

@MainActor @Observable
final class RouteProgressService {
    let store: ProgressStoring
    let celebrations: CelebrationQueue
    private let provider: RouteProviding
    private let calculator: ProgressCalculating
    private(set) var routes: [Route] = []
    private(set) var currentRoute: Route?
    private(set) var currentProgress: RouteProgress?
    private(set) var routeSummaries: [RouteSummary] = []
    private(set) var progressResult: RouteProgressResult = .zero
    private(set) var virtualPosition: (latitude: Double, longitude: Double)?

    init(store: ProgressStoring, provider: RouteProviding, calculator: ProgressCalculating,
         celebrationRules: [CelebrationRule]) {
        self.store = store
        self.provider = provider
        self.calculator = calculator
        celebrations = CelebrationQueue(rules: celebrationRules)
    }

    func load() throws {
        routes = try provider.loadRoutes()
        try reload()
    }

    func select(_ route: Route, at date: Date, reset: Bool = false) throws {
        try store.select(route, at: date, reset: reset)
        celebrations.reset()
        try reload()
    }

    func reload(celebrate: Bool = false) throws {
        let previous = progressResult
        let previousRoute = currentRoute?.id
        let progresses = try store.loadAllProgress()
        currentRoute = try store.loadState().currentRoute
        currentProgress = currentRoute.flatMap { progresses[$0.id] }
        buildSummaries(progresses)
        recompute()
        if celebrate, currentRoute?.id == previousRoute {
            celebrations.enqueue(from: previous, to: progressResult, segments: sortedSegments, route: currentRoute)
        }
    }

    var sortedSegments: [RouteSegment] {
        currentRoute?.segments.sorted { $0.order < $1.order } ?? []
    }

    var routeCoordinates: [(latitude: Double?, longitude: Double?)] {
        sortedSegments.map { ($0.node.latitude, $0.node.longitude) }
    }

    var routeNodeDistances: [Double] {
        sortedSegments.map(\.distanceFromStart)
    }

    var displayModel: RouteProgressViewModel? {
        guard currentRoute != nil else { return nil }
        let segments = sortedSegments
        let result = progressResult
        let doneDistance = currentProgress?.totalDistance ?? 0

        let nodes = RouteDisplayBuilder.nodeItems(
            segments: segments,
            doneDistance: doneDistance,
            nextIndex: result.nextIndex
        )

        let prevName = result.prevIndex.flatMap { segments.indices.contains($0) ? segments[$0].node.name : nil }
        let nextName = result.nextIndex.flatMap { segments.indices.contains($0) ? segments[$0].node.name : nil }

        return RouteProgressViewModel(
            prevName: prevName,
            nextName: nextName,
            remaining: result.remaining,
            nodes: nodes
        )
    }

    var segment: SegmentDisplayItem? {
        RouteDisplayBuilder.segmentDisplay(nodes: displayModel?.nodes ?? [], result: progressResult,
                                           doneDistance: currentProgress?.totalDistance ?? 0)
    }

    var overallProgressFraction: Double {
        currentRoute?.overallProgressFraction(doneDistance: currentProgress?.totalDistance ?? 0) ?? 0
    }

    private func buildSummaries(_ progresses: [UUID: RouteProgress]) {
        var summaries: [RouteSummary] = []

        for route in routes {
            let done = progresses[route.id]?.totalDistance ?? 0
            let percent = route.totalDistance > 0 ? min(done / route.totalDistance * 100, 100) : 0
            summaries.append(
                RouteSummary(
                    route: route,
                    doneDistance: done,
                    percent: percent,
                    totalSteps: progresses[route.id]?.totalSteps ?? 0
                )
            )
        }

        routeSummaries = summaries
    }

    private func recompute() {
        let segments = sortedSegments
        let distances = segments.map(\.distanceFromStart)
        let distance = currentProgress?.totalDistance ?? 0
        progressResult = calculator.calculate(distance: distance, nodeDistances: distances)
        let coords = segments.map { ($0.node.latitude, $0.node.longitude) }
        virtualPosition = RoutePositionCalculator.position(
            coordinates: coords,
            nodeDistances: distances,
            distance: distance
        )
    }
}
