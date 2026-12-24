// 同一事务提交线路进度、已记账汇总和两个健康锚点。
// 依赖 SwiftData。写入期间没有异步挂起点，保存失败时回滚。
// 由 RouteProgressService 和 HealthSyncService 使用。

import Foundation
import CoreData
import SwiftData

struct SwiftDataProgressStore: ProgressStoring {
    let context: ModelContext
    private let save: () throws -> Void

    init(context: ModelContext, save: (() throws -> Void)? = nil) {
        self.context = context
        self.save = save ?? { try context.save() }
    }

    // rollback 会撤销数据库改动，但观察中的 SwiftData 对象可能仍缓存刚写入的值。
    // 同时恢复这些引用，避免重试时以失败的累计值为起点。
    private struct Changes {
        var undo: [() -> Void] = []

        mutating func set<Model: AnyObject, Value>(_ model: Model,
            _ key: ReferenceWritableKeyPath<Model, Value>, _ value: Value) {
            let original = model[keyPath: key]
            undo.append { model[keyPath: key] = original }
            model[keyPath: key] = value
        }
    }

    private func transaction(_ changes: (inout Changes) throws -> Void) throws {
        var writes = Changes()
        do {
            try changes(&writes)
            try save()
        } catch {
            writes.undo.reversed().forEach { $0() }
            context.rollback()
            throw error
        }
    }

    func loadState() throws -> AppState {
        var descriptor = FetchDescriptor<AppState>()
        descriptor.fetchLimit = 1
        if let state = try context.fetch(descriptor).first { return state }
        let state = AppState(hasCompletedOnboarding: false)
        try transaction { _ in context.insert(state) }
        return state
    }

    func loadAllProgress() throws -> [UUID: RouteProgress] {
        let all = try context.fetch(FetchDescriptor<RouteProgress>())
        return Dictionary(all.map { ($0.route.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func selections() throws -> [RouteSelectionPeriod] {
        try context.fetch(FetchDescriptor<RouteSelectionPeriod>(sortBy: [SortDescriptor(\.start)]))
    }

    func journalStart() throws -> Date? {
        try context.fetch(FetchDescriptor<JournalStart>()).first?.date
    }

    func select(_ route: Route, at date: Date, reset: Bool) throws {
        let state = try loadState()
        if !reset, state.currentRoute?.id == route.id { return }
        try transaction { writes in
            for period in try selections() {
                if reset && period.routeID == route.id {
                    context.delete(period)
                } else if period.end == nil {
                    writes.set(period, \.end, date)
                }
            }
            context.insert(RouteSelectionPeriod(routeID: route.id, start: date))
            writes.set(state, \.currentRoute, route)
            if reset {
                let progress = try progressForWriting(route, writes: &writes)
                writes.set(progress, \.totalSteps, 0)
                writes.set(progress, \.totalDistance, 0)
                writes.set(progress, \.updatedAt, date)
                for partner in try context.fetch(FetchDescriptor<CompanionRouteProgress>())
                    where partner.route.id == route.id && partner.companion.isActive {
                    writes.set(partner, \.lastOvertakeLeaderRaw, nil)
                }
            }
        }
    }

    private func progressForWriting(_ route: Route, writes: inout Changes) throws -> RouteProgress {
        if let existing = route.progress { return existing }
        if let saved = try loadAllProgress()[route.id] { return saved }
        let original = route.progress
        writes.undo.append { route.progress = original }
        let created = RouteProgress(route: route)
        context.insert(created)
        route.progress = created
        return created
    }

    func commit(_ update: HealthUpdate, routes: [Route]) throws {
        let state = try loadState()
        let start = try journalStart()
        let profile = try context.fetch(FetchDescriptor<TravelProfile>()).first
        var journal = TravelJournal(context: context)
        try transaction { writes in
            for item in update.totals {
                guard let route = routes.first(where: { $0.id == item.period.routeID }) else {
                    throw CocoaError(.validationMissingMandatoryProperty)
                }
                let previous = item.period.credits.first { $0.day == item.day }
                let steps = max(0, item.total.steps - (previous?.steps ?? 0))
                let distance = max(0, item.total.distance - (previous?.distance ?? 0))
                guard steps > 0 || distance > 0 else { continue }
                let progress = try progressForWriting(route, writes: &writes)
                if distance > 0, let start {
                    if let profile { writes.set(profile, \.meters, profile.meters + distance) }
                    try journal.record(item, route: route, from: progress.totalDistance, increase: distance,
                                       since: start, state: state) { record, amount, lastMovement in
                        if let joined = state.firstCompanionAt, lastMovement >= joined {
                            writes.set(record, \.paired, true)
                        }
                        writes.set(record, \.meters, record.meters + amount)
                    }
                }
                writes.set(progress, \.totalSteps, progress.totalSteps + steps)
                writes.set(progress, \.totalDistance, progress.totalDistance + distance)
                writes.set(progress, \.updatedAt, update.date)
                if let previous {
                    writes.set(previous, \.steps, previous.steps + steps)
                    writes.set(previous, \.distance, previous.distance + distance)
                } else {
                    let credit = RouteDayCredit(day: item.day, steps: steps, distance: distance)
                    context.insert(credit)
                    writes.set(item.period, \.credits, item.period.credits + [credit])
                }
            }
            // 与锚点一起记录需要补查的本地日期。补查失败不影响已确认的线路增量。
            if let profile, !update.changedActivityDays.isEmpty {
                let since = TravelEntry.dayString(profile.since)
                let days = try context.fetch(FetchDescriptor<TravelDay>())
                let existing = Dictionary(uniqueKeysWithValues: days.map { ($0.day, $0) })
                for day in update.changedActivityDays where day >= since {
                    let row = existing[day] ?? TravelDay(day: day, goal: state.dailyStepGoal)
                    if row.modelContext == nil { context.insert(row) }
                    writes.set(row, \.needsActivity, true)
                }
            }
            writes.set(state, \.stepAnchor, update.anchor.steps)
            writes.set(state, \.distanceAnchor, update.anchor.distance)
            writes.set(state, \.lastSyncAt, update.date)
        }
    }
}
