// 根据样本开始时间定位受影响的选线时段。
// 依赖 HealthDataProvider 的系统汇总和 ProgressStoring 的原子提交。
// 由行程同步流程调用，锚点重扫和重复投递都沿用已记账值。

import Foundation

struct HealthUpdate {
    struct Bucket {
        let period: RouteSelectionPeriod
        let day: Date
        let total: HealthSnapshot
        var windows: [TravelWindow] = []
    }

    struct TravelWindow {
        let firstMovement: Date
        let distance: Double?
        var lastMovement: Date?
    }

    let totals: [Bucket]
    let anchor: HealthSyncAnchor
    let date: Date
    var changedActivityDays: Set<String> = []
}

struct HealthSyncService {
    let provider: HealthDataProvider
    let store: ProgressStoring

    func synchronize(routes: [Route]) async throws {
        let state = try store.loadState()
        let periods = try store.selections()
        guard !periods.isEmpty else { return }
        let start = state.installDate
        let journalStart = try store.journalStart() ?? .distantFuture
        let anchor = HealthSyncAnchor(steps: state.stepAnchor, distance: state.distanceAnchor)
        let changes = try await provider.fetchChanges(from: start, anchor: anchor)
        let now = Date.now
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        var daysByPeriod: [Int: Set<Date>] = [:]
        var travelDates: [Int: [Date: [Date]]] = [:]
        var index = 0
        // 两个有序序列只走一遍。闭合边界上的样本归入下一段。
        for date in changes.startDates.sorted() where date >= start && date < now {
            while index < periods.count, let end = periods[index].end, date >= end { index += 1 }
            guard index < periods.count, date >= periods[index].start else { continue }
            let day = calendar.startOfDay(for: date)
            daysByPeriod[index, default: []].insert(day)
            if date >= journalStart && changes.distanceDates.contains(date) {
                travelDates[index, default: [:]][day, default: []].append(date)
            }
        }

        var totals: [HealthUpdate.Bucket] = []
        for index in daysByPeriod.keys.sorted() {
            let period = periods[index]
            for day in (daysByPeriod[index] ?? []).sorted() {
                let lower = max(day, period.start, start)
                let upper = min(day.addingTimeInterval(86400), period.end ?? now, now)
                let total = try await provider.fetchTotal(from: lower, to: upper)
                let dates = travelDates[index]?[day] ?? []
                var windows: [HealthUpdate.TravelWindow] = []
                let local = Calendar.current
                // 跨本地午夜或跨手账启用时刻时，避免把之前的运动计入新卡。
                if let first = dates.first {
                    if lower < journalStart || !local.isDate(first, inSameDayAs: dates.last ?? first) {
                        let groups = Dictionary(grouping: dates, by: local.startOfDay(for:))
                        for midnight in groups.keys.sorted() {
                            guard let next = local.date(byAdding: .day, value: 1, to: midnight),
                                  let date = groups[midnight]?.first else { continue }
                            let snapshot = try await provider.fetchTotal(
                                from: max(lower, midnight, journalStart), to: min(upper, next))
                            windows.append(.init(firstMovement: date, distance: snapshot.distance, lastMovement: groups[midnight]?.last))
                        }
                    } else {
                        windows.append(.init(firstMovement: first, distance: nil, lastMovement: dates.last))
                    }
                }
                totals.append(.init(period: period, day: day, total: total, windows: windows))
            }
        }
        // 查询期间新到达的样本下次重扫。已计入汇总的部分不会再次累计。
        let next = changes.startDates.contains { $0 >= now } ? anchor : changes.anchor
        let today = Calendar.current.startOfDay(for: now)
        let older = Set(changes.startDates.lazy.filter { $0 >= journalStart && $0 < today }
            .map { Calendar.current.startOfDay(for: $0) })
        let activityDays = Set(older.map { TravelEntry.dayString($0) })
        try store.commit(HealthUpdate(totals: totals, anchor: next, date: now,
                                      changedActivityDays: activityDays), routes: routes)
    }
}
