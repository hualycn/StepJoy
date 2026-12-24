// 伙伴选择、强度设置、切换线路与手动调位。
// 依赖 SwiftData，位置始终以已结算的数值为准。
// 由 JourneySyncCoordinator 调用。

import Foundation
import SwiftData

extension CompanionProgressService {
    @discardableResult
    func activate(
        candidate: Companion,
        existingCompanions: [Companion],
        appState: AppState?,
        context: ModelContext,
        route: Route? = nil,
        userStepsForDay: ((Date) -> Int?)? = nil,
        now: Date = .now
    ) -> Companion {
        let previous = appState?.currentCompanion ?? existingCompanions.first { $0.isActive }
        let existing = existingCompanions.first { $0.type == candidate.type }
        let target = existing ?? candidate
        let isAppearanceSwitch = previous.map { $0.id != target.id } ?? false
        let didChangeTarget = previous == nil
            || previous?.mode != candidate.mode
            || previous?.dailySteps != candidate.dailySteps

        if let route, let previous, previous.id == target.id {
            prepareForTargetChange(
                context: context,
                companion: target,
                route: route,
                now: now,
                userStepsForDay: userStepsForDay
            )
        } else if let route, let previous, isAppearanceSwitch {
            settle(context: context, companion: previous, route: route, now: now, userStepsForDay: userStepsForDay)
        }

        if existing == nil {
            context.insert(candidate)
        }
        if let previous, isAppearanceSwitch {
            transferProgressRecords(from: previous, to: target, context: context)
            context.saveAndLog()
        }

        target.personality = candidate.personality
        target.mode = candidate.mode
        target.dailySteps = candidate.dailySteps

        if let route {
            if didChangeTarget {
                reanchorTodaySegment(context: context, companion: target, route: route, now: now)
                settle(
                    context: context,
                    companion: target,
                    route: route,
                    now: now,
                    userStepsForDay: userStepsForDay
                )
            } else {
                ensureProgress(companion: target, route: route, context: context, now: now)
            }
        }

        for companion in existingCompanions where companion.id != target.id {
            companion.isActive = false
        }
        target.isActive = true
        if appState?.firstCompanionAt == nil { appState?.firstCompanionAt = now }
        appState?.currentCompanion = target
        context.saveAndLog()
        return target
    }

    private func transferProgressRecords(
        from source: Companion,
        to target: Companion,
        context: ModelContext
    ) {
        let records = source.progresses
        for record in records {
            let route = record.route
            if let stale = progress(companion: target, route: route, context: context) {
                context.delete(stale)
            }
            record.companion = target
        }
    }

    func start(companion: Companion?, route: Route?, context: ModelContext, now: Date = .now) {
        guard let companion, let route else { return }
        let progress = ensureProgress(companion: companion, route: route, context: context, now: now)
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)

        if calendar.startOfDay(for: progress.settledAt) < todayStart {
            progress.todayMovement = 0
            progress.todayMovementPrior = 0
        }
        progress.todayMovementPrior = progress.todayMovement
        progress.daySegmentStart = activeSegmentStart(for: now)
        progress.todayTargetResolved = false
        progress.settledAt = now
        progress.updatedAt = now
        context.saveAndLog()
    }


    func updatePosition(
        context: ModelContext,
        companion: Companion,
        route: Route,
        displayDistance: Double,
        now: Date = .now,
        userStepsForDay: ((Date) -> Int?)? = nil
    ) {
        let progress = settle(
            context: context,
            companion: companion,
            route: route,
            now: now,
            userStepsForDay: userStepsForDay
        )

        let wasAtEnd = route.totalDistance > 0 && progress.totalDistance >= route.totalDistance
        let clamped = min(max(displayDistance, 0), max(route.totalDistance, 0))
        progress.totalDistance = clamped
        progress.totalSteps = steps(for: clamped)

        if wasAtEnd, clamped < route.totalDistance {
            progress.todayMovementPrior = progress.todayMovement
            progress.daySegmentStart = activeSegmentStart(for: now)
        }

        progress.lastOvertakeLeaderRaw = nil
        let segments = route.segments.sorted { $0.order < $1.order }
        if !segments.isEmpty {
            let index = ProgressCalculator().calculate(
                distance: clamped,
                nodeDistances: segments.map(\.distanceFromStart)
            ).prevIndex ?? 0
            progress.lastReachedNodeIndex = max(progress.lastReachedNodeIndex ?? 0, index)
        }

        progress.settledAt = now
        progress.updatedAt = now
        context.saveAndLog()
    }
}
