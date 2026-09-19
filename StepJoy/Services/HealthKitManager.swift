//
//  HealthKitManager.swift
//  StepJoy
//
//  职责：封装 HealthKit 授权、步数/距离读取与变化监听（HealthDataProvider 的真实实现）。
//  依赖：HealthKit、HealthSnapshot、HealthError。
//  被谁使用：AppContainer 组装，供 MainViewModel 使用。
//
//  监听说明：
//  - 使用 HKObserverQuery 长驻查询，App 在前台（或从挂起恢复到前台）期间，
//    系统健康库中的步数/距离一旦变化即回调，进而触发增量同步。
//  - 当前未开启后台投递（enableBackgroundDelivery）。如需在 App 完全挂起时也被唤醒，
//    需在 Info.plist 的 UIBackgroundModes 中加入 "healthkit"，并显式调用
//    enableBackgroundDelivery(for:frequency:)，此处暂不启用。
//

import Foundation
import HealthKit

final class HealthKitManager: HealthDataProvider {
    private let store: HKHealthStore

    /// 保护 observerQueries / onChange 的串行队列（HKObserverQuery 回调可能在任意线程）。
    private let observerQueue = DispatchQueue(label: "stepjoy.healthkit.observer")
    private var observerQueries: [HKObserverQuery] = []
    private var onChange: (() -> Void)?

    init(store: HKHealthStore = HKHealthStore()) {
        self.store = store
    }

    func requestAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HealthError.dataUnavailable
        }

        let readTypes: Set<HKObjectType> = [
            HKQuantityType(.stepCount),
            HKQuantityType(.distanceWalkingRunning),
        ]
        // 只请求读取权限；authorizationStatus(for:) 仅反映写入权限状态，不反映读取权限，
        // 对只读 App 永远返回 .sharingDenied，因此不能用它判断读取授权。
        try await store.requestAuthorization(toShare: [], read: readTypes)
    }

    func fetchTotal(from: Date, to: Date) async throws -> HealthSnapshot {
        // 全量/今日统计：HKStatisticsQuery 标准口径，与系统健康 App 一致。
        let steps = try await querySumTotal(
            quantityType: HKQuantityType(.stepCount),
            from: from,
            to: to,
            unit: .count()
        )
        let distance = try await querySumTotal(
            quantityType: HKQuantityType(.distanceWalkingRunning),
            from: from,
            to: to,
            unit: .meter()
        )
        return HealthSnapshot(steps: Int(steps), distance: distance)
    }

    func fetchIncrement(from: Date, to: Date) async throws -> HealthSnapshot {
        // 增量与全量都用 HKStatisticsQuery 的“区间重叠匹配”：
        // 步数样本按分钟落库（分钟结束后才写入），游标推进时刻可能早于样本写入时刻，
        // 重叠匹配能保证“查询发起时尚未写入、但样本区间跨过游标边界”的样本在下次查询中被计入，
        // 不会像按 startDate 分段那样把整分钟样本永久跳过。
        let steps = try await querySumTotal(
            quantityType: HKQuantityType(.stepCount),
            from: from,
            to: to,
            unit: .count()
        )
        let distance = try await querySumTotal(
            quantityType: HKQuantityType(.distanceWalkingRunning),
            from: from,
            to: to,
            unit: .meter()
        )
        return HealthSnapshot(steps: Int(steps), distance: distance)
    }

    // MARK: - 授权状态

    func isAuthorizationUndetermined() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        let readTypes: Set<HKObjectType> = [
            HKQuantityType(.stepCount),
            HKQuantityType(.distanceWalkingRunning),
        ]
        do {
            // 该 API 在当前 SDK 中仅提供 completion 回调版本，包装为 async。
            let status: HKAuthorizationRequestStatus = try await withCheckedThrowingContinuation { continuation in
                store.getRequestStatusForAuthorization(toShare: [], read: readTypes) { status, error in
                    if let error {
                        continuation.resume(throwing: error)
                        return
                    }
                    continuation.resume(returning: status)
                }
            }
            // .shouldRequest 表示用户尚未决定，仍可触发系统授权弹窗；
            // .unnecessary / .unknown 表示已回应过（含拒绝/禁用），系统不会再弹窗。
            return status == .shouldRequest
        } catch {
            return false
        }
    }

    // MARK: - 变化监听

    func startObservingChanges(onChange: @escaping () -> Void) {
        guard HKHealthStore.isHealthDataAvailable() else { return }

        observerQueue.async { [weak self] in
            guard let self else { return }
            self.onChange = onChange

            // 幂等：已注册过查询则只替换回调，不重复 execute。
            guard self.observerQueries.isEmpty else { return }

            let observedTypes: [HKQuantityType] = [
                HKQuantityType(.stepCount),
                HKQuantityType(.distanceWalkingRunning),
            ]

            for quantityType in observedTypes {
                let query = HKObserverQuery(
                    sampleType: quantityType,
                    predicate: nil
                ) { [weak self] _, completionHandler, error in
                    // 无论成功与否都要调用 completionHandler，告知系统本次通知已处理。
                    defer { completionHandler() }

                    if error != nil { return }
                    self?.notifyChange()
                }
                self.store.execute(query)
                self.observerQueries.append(query)
            }
        }
    }

    func stopObservingChanges() {
        observerQueue.async { [weak self] in
            guard let self else { return }
            self.observerQueries.forEach { self.store.stop($0) }
            self.observerQueries.removeAll()
            self.onChange = nil
        }
    }

    private func notifyChange() {
        observerQueue.async { [weak self] in
            guard let callback = self?.onChange else { return }
            DispatchQueue.main.async { callback() }
        }
    }

    // MARK: - 数据读取

    private func querySumTotal(
        quantityType: HKQuantityType,
        from: Date,
        to: Date,
        unit: HKUnit
    ) async throws -> Double {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Double, Error>) in
            let predicate = HKQuery.predicateForSamples(withStart: from, end: to, options: [])
            let query = HKStatisticsQuery(
                quantityType: quantityType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, statistics, error in
                if let error {
                    continuation.resume(throwing: Self.mapHealthError(error))
                    return
                }
                let sum = statistics?.sumQuantity()?.doubleValue(for: unit) ?? 0
                continuation.resume(returning: sum)
            }
            store.execute(query)
        }
    }

    /// 把 HealthKit 底层错误映射为 HealthError，便于 ViewModel 识别「未授权/数据不可用」场景。
    private static func mapHealthError(_ error: Error) -> HealthError {
        let nsError = error as NSError
        guard nsError.domain == HKErrorDomain,
              let code = HKError.Code(rawValue: nsError.code) else {
            return .unknown
        }
        switch code {
        case .errorAuthorizationDenied, .errorAuthorizationNotDetermined:
            return .authorizationDenied
        case .errorHealthDataUnavailable:
            return .dataUnavailable
        default:
            return .unknown
        }
    }
}
