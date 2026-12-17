// 按每日 6–22 时的有效时间结算位置，只累加当天重算后的差额。
// 依赖 CompanionProgressCalculator，达到终点后冻结。
// 由行程同步、目标修改和位置调整共用。

import Foundation
import SwiftData

struct CompanionProgressService {

    let overtakeDetector: OvertakeDetector
    let diaryGenerator: DiaryGenerator

    let notifications: NotificationScheduling?

    init(
        notifications: NotificationScheduling? = nil,
        overtakeDetector: OvertakeDetector = OvertakeDetector(),
        diaryGenerator: DiaryGenerator = DiaryGenerator()
    ) {
        self.notifications = notifications
        self.overtakeDetector = overtakeDetector
        self.diaryGenerator = diaryGenerator
    }


    func progress(companion: Companion, route: Route, context: ModelContext) -> CompanionRouteProgress? {
        companion.progresses.first { $0.routeID == route.id }
    }

    @discardableResult
    func ensureProgress(
        companion: Companion,
        route: Route,
        context: ModelContext,
        now: Date = .now
    ) -> CompanionRouteProgress {
        if let existing = progress(companion: companion, route: route, context: context) {
            return existing
        }
        let created = CompanionRouteProgress(
            totalSteps: 0,
            totalDistance: 0,
            updatedAt: now,
            todayMovement: 0,
            settledAt: now,
            daySegmentStart: activeSegmentStart(for: now),
            todayMovementPrior: 0,
            todayTargetSteps: nil,
            todayTargetResolved: false,
            companion: companion,
            route: route
        )
        context.insert(created)
        context.saveAndLog()
        return created
    }

    func currentDistance(routeProgress: CompanionRouteProgress?, route: Route) -> Double {
        CompanionProgressCalculator().currentDistance(routeProgress: routeProgress, route: route)
    }


    @discardableResult
    func settle(
        context: ModelContext,
        companion: Companion,
        route: Route,
        now: Date = .now,
        userStepsForDay: ((Date) -> Int?)? = nil
    ) -> CompanionRouteProgress {
        let progress = ensureProgress(companion: companion, route: route, context: context, now: now)
        let calculator = CompanionProgressCalculator()
        let calendar = Calendar.current
        let totalDistance = max(route.totalDistance, 0)
        let todayStart = calendar.startOfDay(for: now)
        let todayWindowStart = windowStart(for: now)

        var position = calculator.currentDistance(routeProgress: progress, route: route)
        var todayMovement = progress.todayMovement
        var prior = progress.todayMovementPrior
        var segmentStart = progress.daySegmentStart

        let anchor = progress.settledAt
        if anchor < todayStart {
            if position < totalDistance {
                let movement = calculator.accruedMetersAcrossDays(from: anchor, to: todayStart) { day in
                    calculator.fullDayTargetSteps(for: companion, day: day, userStepsForDay: userStepsForDay)
                }
                position = min(position + movement, totalDistance)
            }
            todayMovement = 0
            prior = 0
            segmentStart = todayWindowStart
        }

        let shadowSource = calendar.date(byAdding: .day, value: -1, to: todayStart)
        let yesterdaySteps = shadowSource.flatMap { userStepsForDay?($0) }
        let targetSteps = calculator.todayTargetSteps(for: companion, userYesterdaySteps: yesterdaySteps)
        let targetResolved = companion.mode == .fixed || yesterdaySteps != nil

        let todayAmount = prior + calculator.accruedMeters(
            targetSteps: targetSteps,
            from: segmentStart,
            to: now
        )

        if position < totalDistance {
            position = min(max(position + (todayAmount - todayMovement), 0), totalDistance)
            todayMovement = todayAmount
        }

        progress.totalDistance = position
        progress.totalSteps = steps(for: position)
        progress.todayMovement = todayMovement
        progress.todayMovementPrior = prior
        progress.daySegmentStart = segmentStart
        progress.todayTargetSteps = targetSteps
        progress.todayTargetResolved = targetResolved
        progress.settledAt = now
        progress.updatedAt = now
        context.saveAndLog()
        return progress
    }

    @discardableResult
    func prepareForTargetChange(
        context: ModelContext,
        companion: Companion,
        route: Route,
        now: Date = .now,
        userStepsForDay: ((Date) -> Int?)? = nil
    ) -> CompanionRouteProgress {
        let progress = settle(
            context: context,
            companion: companion,
            route: route,
            now: now,
            userStepsForDay: userStepsForDay
        )
        reanchorTodaySegment(context: context, companion: companion, route: route, now: now)
        return progress
    }

    func reanchorTodaySegment(
        context: ModelContext,
        companion: Companion,
        route: Route,
        now: Date = .now
    ) {
        let progress = ensureProgress(companion: companion, route: route, context: context, now: now)
        progress.todayMovementPrior = progress.todayMovement
        progress.daySegmentStart = activeSegmentStart(for: now)
        progress.todayTargetResolved = false
        progress.settledAt = now
        progress.updatedAt = now
        context.saveAndLog()
    }


    func activeSegmentStart(for date: Date) -> Date {
        max(windowStart(for: date), date)
    }

    private func windowStart(for date: Date) -> Date {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: date)
        return calendar.date(
            byAdding: .hour,
            value: CompanionProgressCalculator.activeStartHour,
            to: todayStart
        ) ?? todayStart
    }

    func steps(for distance: Double) -> Int {
        Int((distance / CompanionProgressCalculator.metersPerStep).rounded())
    }
}
