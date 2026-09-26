//
//  SeedDataImporter.swift
//  StepJoy
//
//  职责：首次启动写入内置线路，老用户按内容版本做增量同步（幂等）。不创建 AppState——
//       全局状态由 RootTabView（UI 首帧）或 SwiftDataProgressStore.loadState（数据层）按需创建，
//       避免三方重复创建，且保证 RootTabView 的「AppState 为空 → 展示 Onboarding」判断在首启成立。
//  依赖：SeedData、SwiftData（Route/RouteNode/RouteSegment/RouteProgress）。
//  被谁使用：StepJoyApp 启动时调用。
//
//  版本机制：SeedData.version 每次内容变更递增，已应用版本记在 UserDefaults。
//  老用户升级后走 syncExistingRoutes：更新线路字段 + 重建路段（路段不承载用户数据，
//  进度存在 RouteProgress 上，因此重建不会丢失用户进度），这样"修正节点里程/坐标"
//  才对已安装用户生效，而不是只有新装用户能看到。
//

import Foundation
import SwiftData

struct SeedDataImporter {
    /// UserDefaults 键：已应用的内置内容版本。
    private static let appliedVersionKey = "cn.hualy.stepjoy.seedDataVersion"

    /// 种子同步入口（保持原方法名，测试与 StepJoyApp 都调用它）。
    /// - 首次安装（线路数为 0）：写入全部线路与节点；
    /// - 老用户：仅当已应用版本低于 SeedData.version 时增量同步；
    /// - 同一版本重复调用不会产生重复数据。
    static func seedIfNeeded(context: ModelContext) throws {
        let routeCount = try context.fetchCount(FetchDescriptor<Route>())
        let appliedVersion = UserDefaults.standard.integer(forKey: appliedVersionKey)

        if routeCount == 0 {
            try insertAllRoutes(context: context)
            UserDefaults.standard.set(SeedData.version, forKey: appliedVersionKey)
            return
        }

        guard appliedVersion < SeedData.version else { return }
        try syncExistingRoutes(context: context)
        UserDefaults.standard.set(SeedData.version, forKey: appliedVersionKey)
    }

    // MARK: - 首次导入

    private static func insertAllRoutes(context: ModelContext) throws {

        var nodeCache: [String: RouteNode] = [:]

        for def in SeedData.routes {
            let route = Route(
                name: def.name,
                summary: def.summary,
                emoji: def.emoji,
                totalDistance: def.totalDistance,
                difficulty: def.difficulty,
                chapterInfo: def.chapterInfo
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

        try context.save()
    }

    // MARK: - 增量同步（老用户）

    /// 按名称更新已有线路、补齐新增线路（含章节），并重建每条线路的路段。
    /// 只更新 Route 的内容字段，不删建 Route 对象本身，因此用户在各条线路上的进度不会丢失。
    private static func syncExistingRoutes(context: ModelContext) throws {
        let existingRoutes = try context.fetch(FetchDescriptor<Route>())
        var routeByName = Dictionary(existingRoutes.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })

        let existingNodes = try context.fetch(FetchDescriptor<RouteNode>())
        var nodeByName = Dictionary(existingNodes.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })

        for def in SeedData.routes {
            let route: Route
            if let found = routeByName[def.name] {
                route = found
                route.summary = def.summary
                route.emoji = def.emoji
                route.totalDistance = def.totalDistance
                route.difficulty = def.difficulty
                // 章节归属也随内容版本补齐：老用户升级后线路库才能把章节聚合到父线路下。
                route.seriesName = def.chapterInfo?.parentName ?? ""
                route.chapterIndex = def.chapterInfo?.index ?? 0
                route.chapterCount = def.chapterInfo?.count ?? 0
            } else {
                route = Route(
                    name: def.name,
                    summary: def.summary,
                    emoji: def.emoji,
                    totalDistance: def.totalDistance,
                    difficulty: def.difficulty,
                    chapterInfo: def.chapterInfo
                )
                context.insert(route)
                let progress = RouteProgress(totalSteps: 0, totalDistance: 0, updatedAt: .now, route: route)
                route.progress = progress
                context.insert(progress)
                routeByName[def.name] = route
            }

            // 路段按定义重建：路段不承载用户数据，重建可保证顺序/里程/节点与最新定义完全一致。
            for segment in route.segments {
                context.delete(segment)
            }
            route.segments = []

            var segments: [RouteSegment] = []
            for (index, nodeDef) in def.nodes.enumerated() {
                let node: RouteNode
                if let found = nodeByName[nodeDef.name] {
                    node = found
                    // 坐标与文案以种子为准（用于修正历史数据错误）
                    if let latitude = nodeDef.latitude, let longitude = nodeDef.longitude {
                        node.latitude = latitude
                        node.longitude = longitude
                    }
                    if !nodeDef.emoji.isEmpty { node.emoji = nodeDef.emoji }
                    if !nodeDef.description.isEmpty { node.nodeDescription = nodeDef.description }
                } else {
                    node = RouteNode(
                        name: nodeDef.name,
                        emoji: nodeDef.emoji,
                        nodeDescription: nodeDef.description,
                        latitude: nodeDef.latitude,
                        longitude: nodeDef.longitude
                    )
                    nodeByName[nodeDef.name] = node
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
        }

        try context.save()
    }
}
