//
//  SeedDataImporter.swift
//  StepJoy
//
//  职责：首次启动时把内置线路/节点/路段写入 SwiftData（幂等）。
//  依赖：SeedData、SwiftData（Route/RouteNode/RouteSegment/RouteProgress/AppState）。
//  被谁使用：StepJoyApp 启动时调用。
//

import Foundation
import SwiftData

struct SeedDataImporter {
    static func seedIfNeeded(context: ModelContext) throws {
        let routeCount = try context.fetchCount(FetchDescriptor<Route>())
        guard routeCount == 0 else { return }

        var nodeCache: [String: RouteNode] = [:]
        var firstRoute: Route?

        for def in SeedData.routes {
            let route = Route(
                name: def.name,
                summary: def.summary,
                emoji: def.emoji,
                totalDistance: def.totalDistance,
                difficulty: def.difficulty
            )
            var segments: [RouteSegment] = []

            for (index, nodeDef) in def.nodes.enumerated() {
                let node: RouteNode
                if let cached = nodeCache[nodeDef.name] {
                    node = cached
                } else {
                    node = RouteNode(name: nodeDef.name, emoji: nodeDef.emoji, nodeDescription: nodeDef.description)
                    nodeCache[nodeDef.name] = node
                    context.insert(node)
                }

                let segment = RouteSegment(
                    order: index,
                    distanceFromStart: nodeDef.distanceFromStart,
                    route: route,
                    node: node
                )
                segments.append(segment)
                context.insert(segment)
            }

            route.segments = segments
            let progress = RouteProgress(totalSteps: 0, totalDistance: 0, updatedAt: .now, route: route)
            route.progress = progress

            context.insert(route)
            context.insert(progress)

            if firstRoute == nil {
                firstRoute = route
            }
        }

        let installedAt = Date.now
        let state = AppState(installDate: installedAt, currentRoute: firstRoute, lastSyncAt: installedAt)
        context.insert(state)
        try context.save()
    }
}