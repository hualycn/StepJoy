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
    func loadProgress(for route: Route) throws -> RouteProgress?
    func saveProgress(_ progress: RouteProgress) throws
}