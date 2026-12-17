//
//  AppContainer.swift
//  StepJoy
//
//  职责：组装真实依赖，统一生成 MainViewModel 与伙伴服务。
//  依赖：ModelContext、各 Service 实现。
//  被谁使用：ContentView。
//

import Foundation
import SwiftData

struct AppContainer {
    let modelContext: ModelContext
    let health: HealthDataProvider

    func makeMainViewModel() -> MainViewModel {
        MainViewModel(
            healthProvider: health,
            routeProvider: SwiftDataRouteProvider(context: modelContext),
            store: SwiftDataProgressStore(context: modelContext),
            calculator: ProgressCalculator(),
            celebrationRules: [NodeCrossedRule()],
            modelContext: modelContext
        )
    }

    /// 伙伴进度服务：纯逻辑 + SwiftData 写入。
    func makeCompanionService() -> CompanionProgressService {
        CompanionProgressService()
    }
}
