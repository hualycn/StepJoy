//
//  HealthKitManager.swift
//  StepJoy
//
//  职责：封装 HealthKit 授权、步数/距离读取（今日统计用统计查询、增量同步用锚点查询）与变化监听
//       （HealthDataProvider 的真实实现）。
//  依赖：HealthKit、HealthSnapshot、HealthError。
//  被谁使用：AppContainer 组装，供 MainViewModel 使用。
//
//  监听说明：
//  - 使用 HKObserverQuery 长驻查询，App 在前台（或从挂起恢复到前台）期间，
//    系统健康库中的步数/距离一旦变化即回调，进而触发增量同步。
//  - 后台投递：App 挂起后想被健康库唤醒，必须满足两件事——
//    ① entitlements 含 `com.apple.developer.healthkit.background-delivery`（iOS 15 起强制）；
//    ② 调用 enableBackgroundDelivery(for:frequency:)。
//    **不要**用 Info.plist 的 UIBackgroundModes："healthkit" 已不是合法取值，
//    上传 App Store 会报 Invalid Info.plist value。
//    步数这类数据系统强制最多每小时唤醒一次（HKUpdateFrequency.hourly 是下限），
//    所以组件/数据在后台的更新上限就是"约每小时一次"。
//  - 增量同步使用 HKAnchoredObjectQuery + 持久化锚点（AppState.stepAnchor/distanceAnchor）：
//    锚点只返回「自上次同步以来新增」的样本，保证频繁同步也不会重复计步。
//

import Foundation
import HealthKit
import OSLog

private let logger = Logger(subsystem: "cn.hualy.app.StepJoy", category: "healthkit")

final class HealthKitManager: HealthDataProvider {
    private let store: HKHealthStore

    /// 按自然日统计区间时使用的谓词选项：**样本归它"开始"的那一天**。
    ///
    /// HealthKit 默认的 `HKQueryOptions` 是「时间段有交集即命中」（见 HKQuery.h：
    /// `HKQueryOptionNone` = "The sample's time period must overlap with the predicate's time period"），
    /// 于是「昨天 23:5x 开始、今天 0:0x 结束」这类跨午夜样本会被**整条**计入今天，
    /// 也会被整条计入昨天（同一条样本被两天各算一次）。
    ///
    /// 症状：跨天后用户还没出门，"今日步数 / 今日距离"却从 0 跳成一个非零值，
    /// 而且往往不在 0 点整发生——手表 / 手环 App 的数据通常凌晨才写进健康库。
    /// 用 `strictStartDate` 后每条样本只属于它开始的那一天，与「健康」App 的按日口径一致。
    static let dayAlignedOptions: HKQueryOptions = [.strictStartDate]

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

    func fetchIncrement(from: Date, anchor: HealthSyncAnchor) async throws -> HealthIncrement {
        // 用锚点查询而非时间窗统计：锚点只返回「自上次同步以来新增」的样本，
        // 因此即使同步非常频繁（健康数据每次变化都会触发），同一笔数据也只计一次。
        // 时间下界 `from` 只在首次同步（无锚点）时生效，用于限定历史起点。
        let steps = try await queryNewSamples(
            quantityType: HKQuantityType(.stepCount),
            from: from,
            anchorData: anchor.steps,
            unit: .count()
        )
        let distance = try await queryNewSamples(
            quantityType: HKQuantityType(.distanceWalkingRunning),
            from: from,
            anchorData: anchor.distance,
            unit: .meter()
        )
        return HealthIncrement(
            snapshot: HealthSnapshot(steps: Int(steps.sum), distance: distance.sum),
            anchor: HealthSyncAnchor(steps: steps.anchor, distance: distance.anchor)
        )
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
                // 后台投递：App 挂起或被系统回收后，健康库一有新的步数/距离样本就唤醒 App，
                // 走 MainViewModel 的监听回调 → 同步 → 收尾链路（线路进度、伙伴差距、组件快照）。
                //
                // 频率 `.immediate` 只是"申请"：步数这类数据系统强制最多每小时一次
                // （HKHealthStore.h：stepCount 的最小频率是 HKUpdateFrequencyHourly），
                // 但不会丢数据——漏掉的样本由增量锚点查询在下次同步时补计。
                //
                // 前置条件是 entitlements 里的 `com.apple.developer.healthkit.background-delivery`：
                // 缺了它本调用会直接失败，App 在后台永远不被唤醒（桌面组件只能靠用户打开 App 更新）。
                // 之前这里忽略了错误，导致"以为开了后台投递、其实一次都没生效"，因此必须把失败记下来。
                self.store.enableBackgroundDelivery(for: quantityType, frequency: .immediate) { success, error in
                    guard !success else { return }
                    logger.error(
                        """
                        后台投递注册失败（\(quantityType.identifier, privacy: .public)）：\
                        \(error?.localizedDescription ?? "unknown", privacy: .public)。
                        请确认 entitlements 含 com.apple.developer.healthkit.background-delivery（iOS 15 起必需）。
                        """
                    )
                }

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
            // 按日统计（今日 / 某一天 / 近 7 天）必须用「样本起点落在区间内」的口径，
            // 否则跨午夜样本会被整条算进新的一天，让"今日"凭空多出一截（口径说明见 dayAlignedOptions）。
            let predicate = HKQuery.predicateForSamples(
                withStart: from,
                end: to,
                options: Self.dayAlignedOptions
            )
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

    // MARK: - 增量读取（锚点查询）

    /// 按锚点拉取新增样本并求和。
    /// - Returns: 新增样本合计值与供下次同步使用的锚点（归档后的 HKQueryAnchor）。
    private func queryNewSamples(
        quantityType: HKQuantityType,
        from: Date,
        anchorData: Data?,
        unit: HKUnit
    ) async throws -> (sum: Double, anchor: Data?) {
        do {
            return try await anchoredSamples(
                quantityType: quantityType,
                from: from,
                anchorData: anchorData,
                unit: unit
            )
        } catch {
            // 锚点失效（例如系统恢复、健康库重建）时清空锚点重试一次，
            // 避免同步因为一个坏锚点永久失败；重试走时间窗，代价是本次可能重复计入少量样本。
            guard anchorData != nil else { throw error }
            return try await anchoredSamples(
                quantityType: quantityType,
                from: from,
                anchorData: nil,
                unit: unit
            )
        }
    }

    /// 单页拉取上限：长期未打开 App 时可能堆积几万条样本，
    /// 之前用 `HKObjectQueryNoLimit` 会把它们一次性拉进内存求和，容易造成卡顿/内存峰值。
    private static let samplePageSize = 1_000
    /// 分页安全阀：防止锚点异常时无限循环。
    private static let maxSamplePages = 100

    private func anchoredSamples(
        quantityType: HKQuantityType,
        from: Date,
        anchorData: Data?,
        unit: HKUnit
    ) async throws -> (sum: Double, anchor: Data?) {
        var anchor = Self.decodeAnchor(anchorData)
        var total = 0.0

        // 分页拉取：每页最多 samplePageSize 条，直到某一页不足一页为止。
        // 锚点只会前进，因此不会重复计数；首页之后锚点非空，不再叠加时间谓词。
        for _ in 0..<Self.maxSamplePages {
            let page = try await fetchSamplePage(
                quantityType: quantityType,
                from: from,
                anchor: anchor,
                unit: unit
            )
            total += page.sum
            anchor = page.anchor
            if page.count < Self.samplePageSize { break }
        }

        return (total, Self.encodeAnchor(anchor))
    }

    /// 拉取一页锚点样本并求和。
    private func fetchSamplePage(
        quantityType: HKQuantityType,
        from: Date,
        anchor: HKQueryAnchor?,
        unit: HKUnit
    ) async throws -> (sum: Double, anchor: HKQueryAnchor?, count: Int) {
        // 有锚点时不再叠加时间谓词：晚写入但起点早于游标的样本也能被计入，且不会重复计数。
        let predicate: NSPredicate? = anchor == nil
            ? HKQuery.predicateForSamples(withStart: from, end: nil, options: [])
            : nil

        return try await withCheckedThrowingContinuation { (
            continuation: CheckedContinuation<(sum: Double, anchor: HKQueryAnchor?, count: Int), Error>
        ) in
            let query = HKAnchoredObjectQuery(
                type: quantityType,
                predicate: predicate,
                anchor: anchor,
                limit: Self.samplePageSize
            ) { _, samples, _, newAnchor, error in
                if let error {
                    continuation.resume(throwing: Self.mapHealthError(error))
                    return
                }
                let typed = samples as? [HKQuantitySample] ?? []
                let sum = typed.reduce(0.0) { $0 + $1.quantity.doubleValue(for: unit) }
                continuation.resume(returning: (sum, newAnchor, typed.count))
            }
            store.execute(query)
        }
    }

    private static func decodeAnchor(_ data: Data?) -> HKQueryAnchor? {
        guard let data else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
    }

    private static func encodeAnchor(_ anchor: HKQueryAnchor?) -> Data? {
        guard let anchor else { return nil }
        return try? NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true)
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
