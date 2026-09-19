//
//  AppContainer.swift
//  StepJoy
//
//  职责：组装真实依赖与 Preview 依赖，统一生成 MainViewModel。
//  依赖：ModelContext、各 Service 实现及其 Mock。
//  被谁使用：ContentView（真实）、#Preview（Mock）。
//

import Foundation
import SwiftData

struct AppContainer {
    let modelContext: ModelContext

    func makeMainViewModel() -> MainViewModel {
        MainViewModel(
            healthProvider: HealthKitManager(),
            routeProvider: SwiftDataRouteProvider(context: modelContext),
            store: SwiftDataProgressStore(context: modelContext),
            calculator: ProgressCalculator(),
            celebrationRules: [NodeCrossedRule()]
        )
    }

    static func makePreviewViewModel() -> MainViewModel {
        MainViewModel(
            healthProvider: MockHealthDataProvider(),
            routeProvider: MockRouteProvider(),
            store: MockProgressStore(),
            calculator: ProgressCalculator(),
            celebrationRules: [NodeCrossedRule()]
        )
    }
}