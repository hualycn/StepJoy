//
//  MockHealthDataProvider.swift
//  StepJoy
//
//  职责：可配置的健康数据提供者，供预览/测试（HealthDataProvider 的 Mock 实现）。
//  依赖：HealthSnapshot、HealthError。
//  被谁使用：AppContainer.makePreviewViewModel、单元测试。
//

import Foundation

final class MockHealthDataProvider: HealthDataProvider {
    var authorized = true
    var shouldFailAuthorization = false
    var totalSteps = 0
    var totalDistance = 0.0
    var incrementSteps = 0
    var incrementDistance = 0.0

    /// 记录监听是否已开启，便于测试断言。
    private(set) var isObserving = false
    private var onChange: (() -> Void)?

    func requestAuthorization() async throws {
        if shouldFailAuthorization {
            throw HealthError.authorizationDenied
        }
        authorized = true
    }

    func fetchTotal(from: Date, to: Date) async throws -> HealthSnapshot {
        HealthSnapshot(steps: totalSteps, distance: totalDistance)
    }

    func fetchIncrement(from: Date, anchor: HealthSyncAnchor) async throws -> HealthIncrement {
        HealthIncrement(
            snapshot: HealthSnapshot(steps: incrementSteps, distance: incrementDistance),
            anchor: .empty
        )
    }

    /// 模拟用户是否尚未决定授权（true 时 requestAuthorization 才会触发“弹窗”）。
    var authorizationUndetermined = false

    func isAuthorizationUndetermined() async -> Bool {
        authorizationUndetermined
    }

    func startObservingChanges(onChange: @escaping () -> Void) {
        isObserving = true
        self.onChange = onChange
    }

    func stopObservingChanges() {
        isObserving = false
        onChange = nil
    }

    // MARK: - 测试辅助

    /// 模拟系统健康库数据发生变化（等价于 HKObserverQuery 回调）。
    func simulateHealthDataChange() {
        onChange?()
    }
}
