// 同步内置线路和节点，保留已有线路的进度和标识。
// 依赖 SwiftData 和 SeedData，版本标记随数据库一起保存。
// 由 StepJoyApp 在启动时调用。

import Foundation
import SwiftData

struct SeedDataImporter {
    static func seedIfNeeded(context: ModelContext) throws {
        let version = "\(SeedData.version)-\(SeedData.contentFingerprint)"
        let metadata = try context.fetch(FetchDescriptor<SeedMetadata>()).first
        let count = try context.fetchCount(FetchDescriptor<Route>())
        guard count != SeedData.routes.count || metadata?.version != version else { return }
        do {
            try syncExistingRoutes(context: context)
            if let metadata {
                metadata.version = version
            } else {
                context.insert(SeedMetadata(version: version))
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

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
                segments.last?.displayEmoji = nodeDef.emoji
                segments.last?.displayDescription = nodeDef.description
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
            for period in try context.fetch(FetchDescriptor<RouteSelectionPeriod>())
            where obsoleteIDs.contains(period.routeID) {
                context.delete(period)
            }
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

/// 与内置线路一起提交，临时内存库、预览和单测互不影响。
@Model
final class SeedMetadata {
    var version: String

    init(version: String) {
        self.version = version
    }
}
