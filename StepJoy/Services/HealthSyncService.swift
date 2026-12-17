// 根据样本开始时间定位受影响的选线时段。
// 依赖 HealthDataProvider 的系统汇总和 ProgressStoring 的原子提交。
// 由行程同步流程调用，锚点重扫和重复投递都沿用已记账值。

import Foundation

struct HealthUpdate {
    struct Bucket {
        let period: RouteSelectionPeriod
        let day: Date
        let total: HealthSnapshot
    }

    let totals: [Bucket]
    let anchor: HealthSyncAnchor
    let date: Date
}

struct HealthSyncService {
    let provider: HealthDataProvider
    let store: ProgressStoring

    func synchronize(routes: [Route]) async throws {
        let state = try store.loadState()
        let periods = try store.selections()
        guard !periods.isEmpty else { return }
        let start = state.installDate
        let anchor = HealthSyncAnchor(steps: state.stepAnchor, distance: state.distanceAnchor)
        let changes = try await provider.fetchChanges(from: start, anchor: anchor)
        let now = Date.now
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        var daysByPeriod: [Int: Set<Date>] = [:]
        var index = 0
        // 两个有序序列只走一遍。闭合边界上的样本归入下一段。
        for date in changes.startDates.sorted() where date >= start && date < now {
            while index < periods.count, let end = periods[index].end, date >= end { index += 1 }
            guard index < periods.count, date >= periods[index].start else { continue }
            daysByPeriod[index, default: []].insert(calendar.startOfDay(for: date))
        }

        var totals: [HealthUpdate.Bucket] = []
        for index in daysByPeriod.keys.sorted() {
            let period = periods[index]
            for day in (daysByPeriod[index] ?? []).sorted() {
                let lower = max(day, period.start, start)
                let upper = min(day.addingTimeInterval(86400), period.end ?? now, now)
                let total = try await provider.fetchTotal(from: lower, to: upper)
                totals.append(.init(period: period, day: day, total: total))
            }
        }
        // 查询期间新到达的样本下次重扫。已计入汇总的部分不会再次累计。
        let next = changes.startDates.contains { $0 >= now } ? anchor : changes.anchor
        try store.commit(HealthUpdate(totals: totals, anchor: next, date: now), routes: routes)
    }
}
