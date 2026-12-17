// 检测节点和领先者变化，生成日记并按开关发出提醒。
// 依赖 SwiftData，位置始终以已结算的数值为准。
// 由 JourneySyncCoordinator 调用。

import Foundation
import SwiftData

extension CompanionProgressService {
    @discardableResult
    func checkNodeProgress(
        context: ModelContext,
        companion: Companion,
        route: Route,
        companionDistance: Double
    ) -> RouteNode? {
        let segments = route.segments.sorted { $0.order < $1.order }
        guard !segments.isEmpty else { return nil }

        let currentIndex = ProgressCalculator().calculate(
            distance: companionDistance,
            nodeDistances: segments.map(\.distanceFromStart)
        ).prevIndex ?? 0

        let progress = ensureProgress(companion: companion, route: route, context: context)

        guard let lastIndex = progress.lastReachedNodeIndex else {
            progress.lastReachedNodeIndex = currentIndex
            context.saveAndLog()
            return nil
        }
        guard currentIndex > lastIndex, segments.indices.contains(currentIndex) else { return nil }

        progress.lastReachedNodeIndex = currentIndex
        context.saveAndLog()

        let node = segments[currentIndex].node
        if currentIndex == segments.count - 1 {
            diaryGenerator.generate(for: .finishRoute, companion: companion, route: route, context: context)
            notifications?.sendInstantNotification(
                type: .routeFinish,
                body: "\(companion.name) 陪你走完了\(route.name)！"
            )
        } else {
            diaryGenerator.generate(for: .reachNode(nodeName: node.name), companion: companion, route: route, context: context)
            notifications?.sendInstantNotification(
                type: .companionReachNode,
                body: "\(companion.name) 到达了\(node.name)"
            )
        }
        return node
    }


    @discardableResult
    func detectOvertakeAndGenerateDiary(
        context: ModelContext,
        companion: Companion,
        route: Route,
        userDistance: Double,
        companionDistance: Double
    ) -> OvertakeEvent? {
        let progress = ensureProgress(companion: companion, route: route, context: context)
        let result = overtakeDetector.detect(
            userDistance: userDistance,
            companionDistance: companionDistance,
            lastKnownLeader: progress.lastOvertakeLeader
        )

        guard let currentLeader = result.type else { return nil }

        if progress.lastOvertakeLeader == nil {
            progress.lastOvertakeLeader = currentLeader
            context.saveAndLog()
            return nil
        }

        guard result.isNewOvertake else { return nil }

        progress.lastOvertakeLeader = currentLeader
        let type = currentLeader

        let event = OvertakeEvent(
            type: type,
            userDistance: result.userDistance,
            companionDistance: result.companionDistance,
            companion: companion,
            route: route
        )
        context.insert(event)
        context.saveAndLog()

        diaryGenerator.generate(
            for: type == .userOvertakes ? .userOvertakes : .companionOvertakes,
            companion: companion,
            route: route,
            context: context
        )

        if type == .companionOvertakes {
            notifications?.sendInstantNotification(
                type: .companionOvertakes,
                body: "\(companion.name) 超过你了！快追上去！"
            )
        }

        return event
    }
}
