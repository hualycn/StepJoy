//
//  SeedDataImporter.swift
//  StepJoy
//
//  职责：首次启动写入内置线路，老用户按内容版本/内容指纹做增量同步（幂等）。不创建 AppState——
//       全局状态由 SwiftDataProgressStore.loadState（唯一创建点）按需创建，
//       保证「AppState 为空 → 展示 Onboarding」在首启成立。
//  依赖：SeedData、SwiftData（Route/RouteNode/RouteSegment/RouteProgress/AppState/伙伴相关模型）。
//  被谁使用：StepJoyApp 启动时调用。
//
//  版本机制：SeedData.version 每次内容变更递增，已应用版本记在 UserDefaults；
//  同时记录内容的稳定指纹，兜住"改了内容但忘记升版本"（见 syncExistingRoutes）。
//  老用户升级后走 syncExistingRoutes：更新线路字段 + 重建路段（路段不承载用户数据，
//  进度存在 RouteProgress 上，因此重建不会丢失用户进度），这样"修正节点里程/坐标"
//  才对已安装用户生效，而不是只有新装用户能看到。
//

import Foundation
import SwiftData

struct SeedDataImporter {
    /// UserDefaults 键：已应用的内置内容版本。
    private static let appliedVersionKey = "cn.hualy.stepjoy.seedDataVersion"
    /// UserDefaults 键：已应用的内置内容指纹。
    private static let appliedFingerprintKey = "cn.hualy.stepjoy.seedDataFingerprint"

    /// 种子同步入口（保持原方法名，测试与 StepJoyApp 都调用它）。
    /// - 首次安装（线路数为 0）：写入全部线路与节点；
    /// - 老用户：已应用版本低于 SeedData.version、或内容指纹变化时增量同步；
    /// - 同一版本重复调用不会产生重复数据。
    static func seedIfNeeded(context: ModelContext) throws {
        let routeCount = try context.fetchCount(FetchDescriptor<Route>())
        let appliedVersion = UserDefaults.standard.integer(forKey: appliedVersionKey)
        let appliedFingerprint = UserDefaults.standard.string(forKey: appliedFingerprintKey)
        let fingerprint = SeedData.contentFingerprint

        if routeCount == 0 {
            try insertAllRoutes(context: context)
            markApplied(version: SeedData.version, fingerprint: fingerprint)
            return
        }

        // 版本号是人工维护的，漏写一次，内容修正就永远同步不到老用户；
        // 指纹由内容本身算出，因此"版本没升但内容变了"同样会触发一次增量同步。
        guard appliedVersion < SeedData.version || appliedFingerprint != fingerprint else { return }
        try syncExistingRoutes(context: context)
        markApplied(version: SeedData.version, fingerprint: fingerprint)
    }

    /// 记录已应用的内容版本与指纹。
    private static func markApplied(version: Int, fingerprint: String) {
        UserDefaults.standard.set(version, forKey: appliedVersionKey)
        UserDefaults.standard.set(fingerprint, forKey: appliedFingerprintKey)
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

        // 本次内容实际用到的节点：用于随后清理不再被任何路段引用的孤儿节点。
        var usedNodeIDs: Set<UUID> = []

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

            // 路段按内容重建：路段不承载用户数据，但要"能就地更新就不删了重建"。
            // 原因有两条：删除后 SwiftData 的关系维护仍可能去读已失效对象（日志里会刷
            // "read a value after it has been invalidated"）；重建也会无谓地多写几百行。
            let existingSegments = route.segments.sorted { $0.order < $1.order }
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

                if index < existingSegments.count {
                    // 就地更新：顺序 / 里程 / 节点都可能被内容修正。
                    let segment = existingSegments[index]
                    segment.order = index
                    segment.distanceFromStart = nodeDef.distanceFromStart
                    segment.node = node
                    segments.append(segment)
                } else {
                    let segment = RouteSegment(
                        order: index,
                        distanceFromStart: nodeDef.distanceFromStart,
                        route: route,
                        node: node
                    )
                    segments.append(segment)
                    context.insert(segment)
                }
                usedNodeIDs.insert(node.id)
            }
            route.segments = segments

            // 内容变短（删掉了末尾节点）时，多出来的旧路段直接删除。
            for segment in existingSegments.dropFirst(def.nodes.count) {
                context.delete(segment)
            }
        }

        try removeObsoleteRoutes(
            context: context,
            seedNames: Set(SeedData.routes.map(\.name)),
            usedNodeIDs: usedNodeIDs
        )
        try context.save()
    }

    /// 删除内容里已不存在的线路，以及不再被任何路段引用的节点。
    ///
    /// 为什么要连带删关联记录：`OvertakeEvent` / `CompanionDiary` / `CompanionRouteProgress`
    /// 都以非可选 `route` 引用线路，直接删 Route 会留下悬空引用（伙伴页按 `$0.route.id` 过滤时可能崩）。
    /// 用户在这些线路上的进度与选中状态也一并清掉，避免"选中一条已下架的线路"。
    private static func removeObsoleteRoutes(
        context: ModelContext,
        seedNames: Set<String>,
        usedNodeIDs: Set<UUID>
    ) throws {
        let obsoleteRoutes = try context.fetch(FetchDescriptor<Route>()).filter { !seedNames.contains($0.name) }

        if !obsoleteRoutes.isEmpty {
            let obsoleteIDs = Set(obsoleteRoutes.map(\.id))
            for event in try context.fetch(FetchDescriptor<OvertakeEvent>())
            where obsoleteIDs.contains(event.route.id) {
                context.delete(event)
            }
            for diary in try context.fetch(FetchDescriptor<CompanionDiary>())
            where obsoleteIDs.contains(diary.route.id) {
                context.delete(diary)
            }
            for progress in try context.fetch(FetchDescriptor<CompanionRouteProgress>())
            where obsoleteIDs.contains(progress.route.id) {
                context.delete(progress)
            }
            for progress in try context.fetch(FetchDescriptor<RouteProgress>())
            where obsoleteIDs.contains(progress.route.id) {
                context.delete(progress)
            }
            for state in try context.fetch(FetchDescriptor<AppState>()) {
                if let current = state.currentRoute, obsoleteIDs.contains(current.id) {
                    state.currentRoute = nil
                }
            }
            for route in obsoleteRoutes {
                context.delete(route)
            }
        }

        // 孤儿节点：内容里删掉唯一的引用者后，节点会留在库里（节点按名字被多条线路复用，
        // 不清理的话这些节点永远不会再被使用）。
        for node in try context.fetch(FetchDescriptor<RouteNode>())
        where !usedNodeIDs.contains(node.id) {
            context.delete(node)
        }
    }
}
