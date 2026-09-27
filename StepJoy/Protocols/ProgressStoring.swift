//
//  ProgressStoring.swift
//  StepJoy
//
//  职责：抽象全局状态与线路进度的持久化读写。
//  依赖：AppState、Route、RouteProgress。
//  被谁使用：MainViewModel；真实实现 SwiftDataProgressStore，Mock 实现 MockProgressStore。
//

import Foundation

protocol ProgressStoring {
    func loadState() throws -> AppState
    func saveState(_ state: AppState) throws
    /// 是否已经存在持久化的全局状态。
    ///
    /// 用于区分"首次安装"（还没有任何状态，需要走引导）与"老用户"（有状态，直接进主界面），
    /// 并保证 AppState 只有一个创建点（`loadState()`），避免多处插入导致重复记录。
    func hasState() throws -> Bool
    func loadProgress(for route: Route) throws -> RouteProgress?
    /// 一次取回全部线路进度（按线路 id 建索引）。线路列表等批量场景用它，避免逐条查询。
    func loadAllProgress() throws -> [UUID: RouteProgress]
    func saveProgress(_ progress: RouteProgress) throws
}
