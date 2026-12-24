// 申请只读权限，查询步数、步行和跑步距离，接收后台投递。
// 依赖 HealthKit 的异步查询描述符。锚点只发现变化，实际数量由系统统计。
// 由 AppEnvironment 注入。

import Foundation
import HealthKit
import OSLog

@MainActor
final class HealthKitManager: HealthDataProvider {
    private let store = HKHealthStore()
    private let types = [HKQuantityType(.stepCount), HKQuantityType(.distanceWalkingRunning)]
    private var observerQueries: [HKObserverQuery] = []
    private var onChange: (@MainActor () async -> Void)?

    func requestAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthError.dataUnavailable }
        try await store.requestAuthorization(toShare: [], read: Set(types))
    }

    func isAuthorizationUndetermined() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        let status = try? await store.statusForAuthorizationRequest(toShare: [], read: Set(types))
        return status == .shouldRequest
    }

    func fetchTotal(from: Date, to: Date) async throws -> HealthSnapshot {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthError.dataUnavailable }
        let interval = HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate)
        let steps = try await sum(.stepCount, unit: .count(), interval: interval)
        let distance = try await sum(.distanceWalkingRunning, unit: .meter(), interval: interval)
        return HealthSnapshot(steps: Int(steps ?? 0), distance: distance ?? 0,
                              hasData: steps != nil || distance != nil)
    }

    private func sum(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, interval: NSPredicate) async throws -> Double? {
        let query = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(identifier), predicate: interval),
            options: .cumulativeSum
        )
        do {
            let result = try await query.result(for: store)
            return result?.sumQuantity()?.doubleValue(for: unit)
        } catch let error as HKError where error.code == .errorNoData {
            // 任一指标没有可见样本，仍然读取另一项。空结果不能证明用户拒绝了读取。
            return nil
        } catch {
            throw Self.mapHealthError(error)
        }
    }

    func fetchChanges(from: Date, anchor: HealthSyncAnchor) async throws -> HealthChanges {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthError.dataUnavailable }
        let steps = try await changes(.stepCount, from: from, data: anchor.steps)
        let distance = try await changes(.distanceWalkingRunning, from: from, data: anchor.distance)
        return HealthChanges(startDates: steps.dates.union(distance.dates),
                             anchor: HealthSyncAnchor(steps: steps.anchor, distance: distance.anchor),
                             distanceDates: distance.positiveDates)
    }

    private func changes(_ type: HKQuantityTypeIdentifier, from: Date, data: Data?) async throws
        -> (dates: Set<Date>, anchor: Data, positiveDates: Set<Date>) {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: nil, options: .strictStartDate)
        let sample = HKSamplePredicate.quantitySample(type: HKQuantityType(type), predicate: predicate)
        var cursor = data.flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0) }
        var canRetry = cursor != nil
        var dates = Set<Date>()
        var positiveDates = Set<Date>()
        let limit = 1000
        while true {
            try Task.checkCancellation()
            let query = HKAnchoredObjectQueryDescriptor(predicates: [sample], anchor: cursor, limit: limit)
            do {
                let page = try await query.result(for: store)
                dates.formUnion(page.addedSamples.map(\.startDate))
                if type == .distanceWalkingRunning {
                    for sample in page.addedSamples where sample.quantity.doubleValue(for: .meter()) > 0 {
                        positiveDates.insert(sample.startDate)
                    }
                }
                if page.addedSamples.count + page.deletedObjects.count < limit {
                    return (dates, try NSKeyedArchiver.archivedData(withRootObject: page.newAnchor,
                                                                   requiringSecureCoding: true), positiveDates)
                }
                guard page.newAnchor != cursor else { throw HealthError.unknown }
                cursor = page.newAnchor
            } catch let error as HKError where error.code == .errorInvalidArgument && canRetry {
                canRetry = false
                cursor = nil
                dates.removeAll()
                positiveDates.removeAll()
            } catch {
                throw Self.mapHealthError(error)
            }
        }
    }

    func startObservingChanges(onChange: @escaping @MainActor () async -> Void) {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        self.onChange = onChange
        guard observerQueries.isEmpty else { return }
        for type in types {
            let query = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, finish, error in
                Task { @MainActor in
                    defer { finish() }
                    guard error == nil else { return }
                    await self?.onChange?()
                }
            }
            observerQueries.append(query)
            store.execute(query)
            store.enableBackgroundDelivery(for: type, frequency: .immediate) { success, error in
                guard !success else { return }
                Logger(subsystem: "cn.hualy.app.StepJoy", category: "healthkit")
                    .error("后台投递注册失败：\(error?.localizedDescription ?? type.identifier)")
            }
        }
    }

    func stopObservingChanges() {
        observerQueries.forEach { store.stop($0) }
        observerQueries.removeAll()
        onChange = nil
    }

    private static func mapHealthError(_ error: Error) -> HealthError {
        switch (error as? HKError)?.code {
        case .errorAuthorizationDenied, .errorAuthorizationNotDetermined: return .authorizationDenied
        case .errorHealthDataUnavailable: return .dataUnavailable
        default: return .unknown
        }
    }
}
