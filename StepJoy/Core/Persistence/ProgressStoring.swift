// 定义进度的读取和事务边界。
// 依赖线路模型及 HealthSyncService 生成的汇总。
// 供行程同步与选线使用。

import Foundation

@MainActor
protocol ProgressStoring {
    func loadState() throws -> AppState
    func loadAllProgress() throws -> [UUID: RouteProgress]
    func selections() throws -> [RouteSelectionPeriod]
    func journalStart() throws -> Date?
    func select(_ route: Route, at date: Date, reset: Bool) throws
    func commit(_ update: HealthUpdate, routes: [Route]) throws
}
