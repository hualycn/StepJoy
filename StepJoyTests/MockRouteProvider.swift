//
//  MockRouteProvider.swift
//  StepJoy
//
//  职责：返回预构造线路列表，供预览/测试（RouteProviding 的 Mock 实现）。
//  依赖：Route、RouteNode、RouteSegment。
//  被谁使用：AppContainer.makePreviewViewModel、单元测试。
//

import Foundation

@testable import StepJoy

struct MockRouteProvider: RouteProviding {
    func loadRoutes() throws -> [Route] {
        [
            Self.makeRoute(
                name: "环湖漫游",
                summary: "绕湖而行，一圈约 60 公里。沿途经过码头、亭台、小洲与观景台，适合周末长距离徒步。",
                emoji: "🚴",
                totalDistance: 60000,
                difficulty: .moderate,
                nodes: [
                    // 模拟坐标（非真实地标），仅供预览/测试地图展示。
                    ("湖畔码头", "🚣", "旅程起点，湖水清澈见底，小船随波轻摇", 0, 30.600, 114.300),
                    ("樱花亭", "🌸", "春日限定的粉色长廊，花瓣随风飘落", 12000, 30.615, 114.335),
                    ("白鹭洲", "🦢", "白鹭群栖的小洲，观鸟胜地", 28000, 30.585, 114.370),
                    ("观景台", "🔭", "俯瞰全湖的最佳位置，远山如黛", 45000, 30.555, 114.345),
                    ("湖心岛", "🏝️", "环湖终点，岛上有座百年灯塔", 60000, 30.570, 114.310),
                ]
            ),
            Self.makeRoute(
                name: "城市散步",
                summary: "漫步城市巷陌，约 15 公里。穿梭于公园、老街与江畔之间，轻松探索城市肌理。",
                emoji: "🏙️",
                totalDistance: 15000,
                difficulty: .easy,
                nodes: [
                    ("中央公园", "🌳", "城市绿肺，晨跑者的天堂", 0, 30.630, 114.280),
                    ("老城街区", "🏘️", "青石板路两旁，老店铺鳞次栉比", 4000, 30.640, 114.300),
                    ("江畔大道", "🌉", "沿江漫步，晚风习习", 9000, 30.650, 114.320),
                    ("城市阳台", "🌇", "终点观景平台，城市天际线尽收眼底", 15000, 30.660, 114.340),
                ]
            ),
        ]
    }

    private static func makeRoute(
        name: String,
        summary: String,
        emoji: String,
        totalDistance: Double,
        difficulty: RouteDifficulty,
        nodes: [(String, String, String, Double, Double, Double)]
    ) -> Route {
        let route = Route(name: name, summary: summary, emoji: emoji, totalDistance: totalDistance, difficulty: difficulty)
        for (index, tuple) in nodes.enumerated() {
            let node = RouteNode(
                name: tuple.0,
                emoji: tuple.1,
                nodeDescription: tuple.2,
                latitude: tuple.4,
                longitude: tuple.5
            )
            let segment = RouteSegment(
                order: index,
                distanceFromStart: tuple.3,
                route: route,
                node: node
            )
            route.segments.append(segment)
        }
        return route
    }
}
