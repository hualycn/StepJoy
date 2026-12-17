//
//  RouteSegment.swift
//  StepJoy
//
//  职责：线路与节点的中间关联（顺序 + 距起点距离），实现节点多线路共用。
//  依赖：SwiftData、Route、RouteNode。
//  被谁使用：SeedDataImporter、MainViewModel（排序后映射节点距离）。
//

import Foundation
import SwiftData

@Model
final class RouteSegment {
    var id: UUID
    var order: Int
    var distanceFromStart: Double
    var route: Route
    var node: RouteNode
    // 环线两端共用同一个地点，文案和图标属于各自的路段。
    var displayEmoji: String?
    var displayDescription: String?

    init(id: UUID = UUID(), order: Int, distanceFromStart: Double, route: Route, node: RouteNode) {
        self.id = id
        self.order = order
        self.distanceFromStart = distanceFromStart
        self.route = route
        self.node = node
    }
}