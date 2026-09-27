//
//  MockProgressStore.swift
//  StepJoy
//
//  职责：内存字典实现的进度存储，供预览/测试（ProgressStoring 的 Mock 实现）。
//  依赖：AppState、Route、RouteProgress。
//  被谁使用：AppContainer.makePreviewViewModel、单元测试。
//

import Foundation

final class MockProgressStore: ProgressStoring {
    private var state: AppState?
    private var progresses: [UUID: RouteProgress] = [:]

    func loadState() throws -> AppState {
        if let state {
            return state
        }
        let created = AppState(installDate: .now, currentRoute: nil, lastSyncAt: .now)
        state = created
        return created
    }

    func saveState(_ state: AppState) throws {
        self.state = state
    }

    func hasState() throws -> Bool {
        state != nil
    }

    func loadProgress(for route: Route) throws -> RouteProgress? {
        progresses[route.id]
    }

    func loadAllProgress() throws -> [UUID: RouteProgress] {
        progresses
    }

    func saveProgress(_ progress: RouteProgress) throws {
        progresses[progress.route.id] = progress
    }
}
