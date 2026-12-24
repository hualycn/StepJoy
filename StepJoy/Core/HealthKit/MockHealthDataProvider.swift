// 为预览和自动化测试模拟可延迟到达的健康记录。
// 依赖 HealthDataProvider。时间区间与生产查询一致。
// 只参与 Debug 构建。

#if DEBUG
import Foundation

final class MockHealthDataProvider: HealthDataProvider {
    struct Sample {
        let date: Date
        let steps: Int
        let distance: Double
    }

    var authorized = true
    var shouldFailAuthorization = false
    var authorizationUndetermined = false
    var totalSteps = 0
    var totalDistance = 0.0
    var hasData = true
    var failChanges = false
    var failTotals = false
    var replay = false
    var beforeRead: (() async -> Void)?
    private(set) var reads = 0
    private(set) var isObserving = false
    private(set) var deliveriesFinished = 0
    private var onChange: (@MainActor () async -> Void)?
    private var samples: [Sample] = []

    func add(at date: Date = .now, steps: Int = 0, distance: Double = 0) {
        samples.append(Sample(date: date, steps: steps, distance: distance))
    }

    func replaceSamples(with samples: [Sample]) {
        self.samples = samples
        replay = true
    }

    func requestAuthorization() async throws {
        authorized = !shouldFailAuthorization
        if !authorized { throw HealthError.authorizationDenied }
    }

    func isAuthorizationUndetermined() async -> Bool { authorizationUndetermined }

    func fetchTotal(from: Date, to: Date) async throws -> HealthSnapshot {
        guard authorized else { throw HealthError.authorizationDenied }
        if failTotals { throw HealthError.unknown }
        let values = samples.filter { from <= $0.date && $0.date < to }
        let steps = values.reduce(0) { $0 + $1.steps }
        let distance = values.reduce(0.0) { $0 + $1.distance }
        return HealthSnapshot(steps: to.timeIntervalSince(from) > 86400 || values.isEmpty ? totalSteps : steps,
                              distance: to.timeIntervalSince(from) > 86400 || values.isEmpty ? totalDistance : distance, hasData: hasData)
    }

    func fetchChanges(from: Date, anchor: HealthSyncAnchor) async throws -> HealthChanges {
        reads += 1
        await beforeRead?()
        guard authorized else { throw HealthError.authorizationDenied }
        if failChanges { throw HealthError.unknown }
        let offset = replay ? 0 : anchor.steps.flatMap { Int(String(decoding: $0, as: UTF8.self)) } ?? 0
        let dates = samples.dropFirst(offset).map(\.date).filter { $0 >= from }
        let cursor = Data(String(samples.count).utf8)
        let distances = samples.dropFirst(offset).filter { $0.date >= from && $0.distance > 0 }.map(\.date)
        return HealthChanges(startDates: Set(dates), anchor: .init(steps: cursor, distance: cursor),
                             distanceDates: Set(distances))
    }

    func startObservingChanges(onChange: @escaping @MainActor () async -> Void) {
        isObserving = true
        self.onChange = onChange
    }

    func stopObservingChanges() {
        isObserving = false
        onChange = nil
    }

    @discardableResult
    func simulateHealthDataChange() -> Task<Void, Never> {
        Task {
            await onChange?()
            deliveriesFinished += 1
        }
    }
}
#endif
