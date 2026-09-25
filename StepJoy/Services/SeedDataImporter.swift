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
                    node = RouteNode(
                        name: nodeDef.name,
                        emoji: nodeDef.emoji,
                        nodeDescription: nodeDef.description,
                        latitude: nodeDef.latitude,
                        longitude: nodeDef.longitude
                    )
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
        }

        let installedAt = Date.now
        // 首次安装不默认选线：currentRoute 留空，由用户在主页右上角主动选择；
        // 同步游标仍从安装时刻起算，选线后的首次同步会补计安装以来的步数。
        let state = AppState(installDate: installedAt, currentRoute: nil, lastSyncAt: installedAt)
        context.insert(state)
        try context.save()
    }
}