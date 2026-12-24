// 读取今日活动，维护每日缓存、七日趋势和距离均值。
// 依赖 HealthDataProvider 与 SwiftData。历史展示独立于选线范围。
// 由 JourneySyncCoordinator 刷新，首页、伙伴和组件共同读取。

import Foundation
import SwiftData
import Observation

@MainActor @Observable
final class DailyActivityService {
    private let healthProvider: HealthDataProvider
    private let modelContext: ModelContext
    private(set) var todayReadAt: Date?
    private(set) var noVisibleData = false
    private var todayDataDay: Date?
    private(set) var todaySteps = 0
    private(set) var todayDistance = 0.0
    private(set) var todayCalories = 0.0
    private(set) var todayActiveMinutes = 0
    private(set) var recentAvgDailyDistance: Double = 0
    private(set) var weeklyData: [DailyStepRecord] = []
    var hasFreshTodayData: Bool {
        guard let todayDataDay else { return false }
        return Calendar.current.isDate(todayDataDay, inSameDayAs: .now)
    }
    private static let dailyFinalizeThresholdDays = 3
    private static let historyRefreshInterval: TimeInterval = 10 * 60
    private static let averageRefreshInterval: TimeInterval = 60 * 60
    private var lastHistoryRefreshAt: Date?
    private var lastAverageRefreshAt: Date?
    private var lastWeeklyDay: Date?
    static let recentAverageDays: Double = 7
    private static let kcalPerStep = 0.04
    private static let stepsPerActiveMinute = 100

    init(health: HealthDataProvider, context: ModelContext) {
        healthProvider = health
        modelContext = context
    }

    func refresh(forceHistory: Bool) async throws {
        rolloverTodayIfNeeded()
        let now = Date.now
        let start = Calendar.current.startOfDay(for: now)
        let today = try await healthProvider.fetchTotal(from: start, to: now)
        noVisibleData = !today.hasData
        if today.hasData {
            todaySteps = today.steps
            todayDistance = today.distance
            todayCalories = Double(todaySteps) * Self.kcalPerStep
            todayActiveMinutes = todaySteps / Self.stepsPerActiveMinute
            todayDataDay = start
            todayReadAt = now
        } else {
            clearToday()
        }
        await refreshHistoryIfNeeded(force: forceHistory)
    }

    private func clearToday() {
        todayDataDay = nil
        todaySteps = 0
        todayDistance = 0
        todayCalories = 0
        todayActiveMinutes = 0
    }

    @discardableResult
    func rolloverTodayIfNeeded(now: Date = .now) -> Bool {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        guard let day = todayDataDay, !calendar.isDate(day, inSameDayAs: today) else { return false }

        clearToday()
        updateTodayBarFromLiveValues(now: now)
        return true
    }


    func userSteps(on day: Date) -> Int? {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) {
            return hasFreshTodayData ? todaySteps : nil
        }
        return dailyRecord(for: day, calendar: calendar)?.steps
    }

    var yesterdaySteps: Int? {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
        return userSteps(on: yesterday)
    }

    private func dailyRecord(for day: Date, calendar: Calendar) -> DailyStepRecord? {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        let descriptor = FetchDescriptor<DailyStepRecord>(
            predicate: #Predicate { record in
                record.date >= start && record.date < end
            },
            sortBy: [SortDescriptor(\.date)]
        )
        return (try? modelContext.fetch(descriptor))?.first
    }

    func loadDailyStepRecords(days: [Date]) async {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let missingDays = days
            .map { calendar.startOfDay(for: $0) }
            .filter { $0 < today && dailyRecord(for: $0, calendar: calendar) == nil }
        guard !missingDays.isEmpty else { return }

        for day in Set(missingDays).sorted() {
            guard let snapshot = await fetchDailySnapshot(for: day, calendar: calendar) else { continue }
            let daysAgo = calendar.dateComponents([.day], from: day, to: today).day ?? 0
            let isFinalized = daysAgo >= Self.dailyFinalizeThresholdDays
            upsertDailyRecord(date: day, snapshot: snapshot, cached: nil, isFinalized: isFinalized)
            if let index = weeklyData.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: day) }) {
                weeklyData[index] = DailyStepRecord(
                    date: day,
                    steps: snapshot.steps,
                    distance: snapshot.distance,
                    isFinalized: isFinalized
                )
            }
        }
        modelContext.saveAndLog()
    }


    // 迟到的运动也可能早于七日图。只重查发生变化的自然日，不估算缺失值。
    func refreshTravelDays() async throws -> [DailyStepRecord] {
        let request = FetchDescriptor<TravelDay>(predicate: #Predicate { $0.needsActivity })
        let pending = try modelContext.fetch(request)
        let calendar = Calendar.current
        var refreshed: [DailyStepRecord] = []
        for item in pending {
            try Task.checkCancellation()
            guard let day = TravelCalendar.date(item.day, local: true),
                  let snapshot = await fetchDailySnapshot(for: day, calendar: calendar) else { continue }
            let record = DailyStepRecord(date: day, steps: snapshot.steps, distance: snapshot.distance)
            refreshed.append(record)
            if let index = weeklyData.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: day) }) {
                weeklyData[index] = record
            }
        }
        return refreshed
    }

    private func refreshHistoryIfNeeded(force: Bool) async {
        let today = Calendar.current.startOfDay(for: .now)
        let dayChanged = lastWeeklyDay != today
        if force || dayChanged || shouldRefresh(lastHistoryRefreshAt, interval: Self.historyRefreshInterval) {
            await loadWeeklyData(forceRefresh: force)
            lastHistoryRefreshAt = .now
            lastWeeklyDay = today
        } else {
            updateTodayBarFromLiveValues()
        }
        if force || dayChanged || shouldRefresh(lastAverageRefreshAt, interval: Self.averageRefreshInterval) {
            await refreshRecentAverage()
            lastAverageRefreshAt = .now
        }
    }

    private func shouldRefresh(_ lastRefresh: Date?, interval: TimeInterval) -> Bool {
        guard let lastRefresh else { return true }
        return Date.now.timeIntervalSince(lastRefresh) >= interval
    }

    private func updateTodayBarFromLiveValues(now: Date = .now) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        guard let index = weeklyData.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: today) }) else { return }
        weeklyData[index] = DailyStepRecord(date: today, steps: todaySteps, distance: todayDistance, hasData: hasFreshTodayData)
    }

    private func refreshRecentAverage() async {
        let calendar = Calendar.current
        let end = Date()
        guard let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: end)) else { return }
        do {
            let week = try await healthProvider.fetchTotal(from: start, to: end)
            guard week.hasData else {
                recentAvgDailyDistance = 0
                return
            }
            recentAvgDailyDistance = week.distance / Self.recentAverageDays
        } catch {
        }
    }


    private func loadWeeklyData(forceRefresh: Bool = false) async {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let dates: [Date] = (0..<7).reversed().compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: today)
        }
        guard let earliest = dates.first else { return }

        let descriptor = FetchDescriptor<DailyStepRecord>(
            predicate: #Predicate { record in
                record.date >= earliest && record.date <= today
            },
            sortBy: [SortDescriptor(\.date)]
        )
        let cached = (try? modelContext.fetch(descriptor)) ?? []

        var result: [DailyStepRecord] = []
        for date in dates {
            if calendar.isDate(date, inSameDayAs: today) {
                result.append(DailyStepRecord(date: date, steps: todaySteps, distance: todayDistance, hasData: hasFreshTodayData))
                continue
            }

            let cachedForDay = cached.first { calendar.isDate($0.date, inSameDayAs: date) }
            let daysAgo = calendar.dateComponents([.day], from: date, to: today).day ?? 0
            if !forceRefresh, let cachedForDay, cachedForDay.isFinalized == true {
                result.append(cachedForDay)
                continue
            }

            if let snapshot = await fetchDailySnapshot(for: date, calendar: calendar) {
                let isFinalized = daysAgo >= Self.dailyFinalizeThresholdDays
                upsertDailyRecord(
                    date: date,
                    snapshot: snapshot,
                    cached: cachedForDay,
                    isFinalized: isFinalized
                )
                result.append(DailyStepRecord(date: date, steps: snapshot.steps, distance: snapshot.distance))
            } else {
                result.append(cachedForDay ?? DailyStepRecord(date: date, hasData: false))
            }
        }

        modelContext.saveAndLog()
        weeklyData = result.sorted { $0.date < $1.date }
    }

    private func fetchDailySnapshot(for date: Date, calendar: Calendar) async -> (steps: Int, distance: Double)? {
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: date) ?? date.addingTimeInterval(86400)
        do {
            let snapshot = try await healthProvider.fetchTotal(from: date, to: dayEnd)
            guard snapshot.hasData else { return nil }
            return (snapshot.steps, snapshot.distance)
        } catch {
            return nil
        }
    }

    private func upsertDailyRecord(
        date: Date,
        snapshot: (steps: Int, distance: Double),
        cached: DailyStepRecord?,
        isFinalized: Bool
    ) {
        if let cached {
            cached.steps = snapshot.steps
            cached.distance = snapshot.distance
            cached.isFinalized = isFinalized
        } else {
            modelContext.insert(
                DailyStepRecord(
                    date: date,
                    steps: snapshot.steps,
                    distance: snapshot.distance,
                    isFinalized: isFinalized
                )
            )
        }
    }
}
