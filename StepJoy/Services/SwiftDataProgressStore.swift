//
//  SwiftDataProgressStore.swift
//  StepJoy
//
//  职责：基于 SwiftData 持久化全局状态与线路进度（ProgressStoring 的真实实现）。
//  依赖：ModelContext、AppState、Route、RouteProgress。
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
        if let existing = try fetchCurrentState() {
            return existing
        }
        let state = AppState(installDate: .now, currentRoute: nil, lastSyncAt: .now)
        context.insert(state)
        try context.save()
        return state
    }

    func saveState(_ state: AppState) throws {
        // 全局状态应保持唯一一条记录：已存在则就地同步全部字段，避免重复插入与字段丢失。
        guard let existing = try fetchCurrentState() else {
            context.insert(state)
            try context.save()
            return
        }
        // 传入的就是库里的那条记录（调用方直接改了属性），无需再逐个拷贝。
        guard existing !== state else {
            try context.save()
            return
        }
        existing.installDate = state.installDate
        existing.currentRoute = state.currentRoute
        existing.lastSyncAt = state.lastSyncAt
        existing.stepAnchor = state.stepAnchor
        existing.distanceAnchor = state.distanceAnchor
        existing.currentCompanion = state.currentCompanion
        existing.dailyStepGoal = state.dailyStepGoal
        try context.save()
    }

    /// 全局状态唯一一条记录：取第一条即可，无需把整表取回。
    private func fetchCurrentState() throws -> AppState? {
        var descriptor = FetchDescriptor<AppState>()
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func loadProgress(for route: Route) throws -> RouteProgress? {
        let routeID = route.id
        let descriptor = FetchDescriptor<RouteProgress>(predicate: #Predicate { $0.route.id == routeID })
        if let matched = try? context.fetch(descriptor).first {
            return matched
        }
        // 兜底：关系键路径谓词在个别系统版本上可能不稳定，退化为内存过滤（进度记录与线路同量级，成本很低）。
        return try context.fetch(FetchDescriptor<RouteProgress>()).first { $0.route.id == routeID }
    }

    func loadAllProgress() throws -> [UUID: RouteProgress] {
        let all = try context.fetch(FetchDescriptor<RouteProgress>())
        return Dictionary(all.map { ($0.route.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func saveProgress(_ progress: RouteProgress) throws {
        let routeID = progress.route.id
        let descriptor = FetchDescriptor<RouteProgress>(predicate: #Predicate { $0.route.id == routeID })
        let matched = try? context.fetch(descriptor).first
        let existing: RouteProgress?
        if let matched {
            existing = matched
        } else {
            // 兜底：关系键路径谓词在个别系统版本上可能不稳定，退化为内存过滤。
            existing = try context.fetch(FetchDescriptor<RouteProgress>()).first { $0.route.id == routeID }
        }
        if let existing {
            existing.totalSteps = progress.totalSteps
            existing.totalDistance = progress.totalDistance
            existing.updatedAt = progress.updatedAt
        } else {
            context.insert(progress)
        }
        try context.save()
    }
}
