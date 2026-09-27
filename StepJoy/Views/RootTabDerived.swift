//
//  RootTabDerived.swift
//  StepJoy
//
//  职责：RootTabView 的派生展示值——顶部里程碑横幅的内容、伙伴距离与虚拟坐标。
//       这些都是纯计算，从视图里下沉到这里后可以单独测试，视图只负责渲染。
//  依赖：Companion、CompanionRouteProgress、Route、RouteNode、CompanionProgressService、RoutePositionCalculator。
//  被谁使用：RootTabView。
//

import Foundation

/// 顶部里程碑横幅要展示的内容。
/// 优先级：走完整条线路（情绪价值最高）> 队列里待庆祝的节点到达。
/// `id` 用于强制换新视图实例，保证连续两条横幅都会重新播放出现动画与自动消失。
struct MilestoneBannerContent: Equatable {
    let id: String
    let title: String
    let subject: String
    let emoji: String
    let isMajor: Bool

    /// - Parameters:
    ///   - finishedRouteName: 刚刚走完的线路名（nil 表示没有线路完成事件）。
    ///   - celebratedNode: 当前待庆祝的节点（nil 表示庆祝队列为空）。
    static func make(finishedRouteName: String?, celebratedNode: RouteNode?) -> MilestoneBannerContent? {
        if let routeName = finishedRouteName {
            return MilestoneBannerContent(
                id: "finish-\(routeName)",
                title: "你走完了整条线路",
                subject: routeName,
                emoji: "🏁",
                isMajor: true
            )
        }
        if let node = celebratedNode {
            return MilestoneBannerContent(
                id: "node-\(node.name)",
                title: "抵达新节点",
                subject: node.name,
                emoji: node.emoji,
                isMajor: false
            )
        }
        return nil
    }
}

/// 伙伴在界面上的位置派生值（当前线路的距离与虚拟坐标）。
struct CompanionDisplay {
    let companion: Companion?
    let route: Route?
    /// 与 `routeNodeDistances` 对齐的节点坐标（与底图坐标系一致）。
    let routeCoordinates: [(latitude: Double?, longitude: Double?)]
    let routeNodeDistances: [Double]
    /// 伙伴在当前线路的进度记录；nil 表示伙伴尚未在这条线路上起步。
    let progress: CompanionRouteProgress?
    /// 用户昨天步数（影子模式目标）；nil 表示无数据，由计算器回退默认强度。
    let userYesterdaySteps: Int?
    private let service: CompanionProgressService

    init(
        companion: Companion?,
        route: Route?,
        routeCoordinates: [(latitude: Double?, longitude: Double?)],
        routeNodeDistances: [Double],
        progress: CompanionRouteProgress?,
        userYesterdaySteps: Int?,
        service: CompanionProgressService
    ) {
        self.companion = companion
        self.route = route
        self.routeCoordinates = routeCoordinates
        self.routeNodeDistances = routeNodeDistances
        self.progress = progress
        self.userYesterdaySteps = userYesterdaySteps
        self.service = service
    }

    /// 伙伴当前距离（历史累计 + 今日渐进）。
    var distance: Double {
        guard let companion, let route else { return 0 }
        return service.currentDistance(
            for: companion,
            routeProgress: progress,
            route: route,
            userYesterdaySteps: userYesterdaySteps
        )
    }

    /// 伙伴在线路上的虚拟坐标（供地图标记显示）。
    /// 只要伙伴已经在这条线路上起步（存在进度记录）就给出坐标——距离为 0 时落在起点。
    /// 之前用 `distance > 0` 判断，会把"刚切到新线路 / 今天 6:00 前"的伙伴整个从地图上抹掉，
    /// 看起来就像"小伙伴不见了"（首页路段条、伙伴页此时都还在显示它）。
    var virtualPosition: (latitude: Double, longitude: Double)? {
        guard progress != nil else { return nil }
        return RoutePositionCalculator.position(
            coordinates: routeCoordinates,
            nodeDistances: routeNodeDistances,
            distance: max(distance, 0)
        )
    }
}
