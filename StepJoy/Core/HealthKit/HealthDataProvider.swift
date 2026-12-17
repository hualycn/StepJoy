// 隔离健康授权、聚合读取、变更查询及系统观察回调。
// 依赖 HealthSnapshot 和 HealthChanges。
// 供同步与每日活动服务使用，预览和测试可替换数据源。

import Foundation

@MainActor
protocol HealthDataProvider {
    func requestAuthorization() async throws
    func isAuthorizationUndetermined() async -> Bool
    func fetchTotal(from: Date, to: Date) async throws -> HealthSnapshot
    func fetchChanges(from: Date, anchor: HealthSyncAnchor) async throws -> HealthChanges
    func startObservingChanges(onChange: @escaping @MainActor () async -> Void)
    func stopObservingChanges()
}
