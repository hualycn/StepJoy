//
//  SwiftDataProgressStore.swift
//  StepJoy
//
//  职责：基于 SwiftData 持久化全局状态与线路进度（ProgressStoring 的真实实现）。
//  依赖：ModelContext、AppState、Route、RouteProgress、StoreError。
//  被谁使用：AppContainer 组装，供 MainViewModel 使用。
//

import Foundation
import SwiftData

final class SwiftDataProgressStore: ProgressStoring {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func loadState() throws -> AppState {
        let states = try context.fetch(FetchDescriptor<AppState>())
        if let existing = states.first {
            return existing
        }
        let state = AppState(installDate: .now, currentRoute: nil, lastSyncAt: .now)
        context.insert(state)
        try context.save()
        return state
    }

    func saveState(_ state: AppState) throws {
        // 全局状态应保持唯一一条记录：已存在则就地更新 currentRoute 与 lastSyncAt，避免重复插入。
        let states = try context.fetch(FetchDescriptor<AppState>())
        if let existing = states.first {
            existing.currentRoute = state.currentRoute
            existing.lastSyncAt = state.lastSyncAt
        } else {
            context.insert(state)
        }
        try context.save()
    }

    func loadProgress(for route: Route) throws -> RouteProgress? {
        let all = try context.fetch(FetchDescriptor<RouteProgress>())
        return all.first { $0.route.id == route.id }
    }

    func saveProgress(_ progress: RouteProgress) throws {
        let all = try context.fetch(FetchDescriptor<RouteProgress>())
        if let existing = all.first(where: { $0.route.id == progress.route.id }) {
            existing.totalSteps = progress.totalSteps
            existing.totalDistance = progress.totalDistance
            existing.updatedAt = progress.updatedAt
        } else {
            context.insert(progress)
        }
        try context.save()
    }
}