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
            celebrationRules: [NodeCrossedRule()],
            modelContext: modelContext
        )
    }

    /// 伙伴进度服务：纯逻辑 + SwiftData 写入，真实与 Preview 共用同一实现。
    func makeCompanionService() -> CompanionProgressService {
        CompanionProgressService()
    }

    static func makePreviewViewModel() -> MainViewModel {
        do {
            // Preview 用内存容器提供 modelContext（仅 DailyStepRecord 缓存会写入）。
            let schema = Schema([DailyStepRecord.self])
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            let container = try ModelContainer(for: schema, configurations: [configuration])
            return MainViewModel(
                healthProvider: MockHealthDataProvider(),
                routeProvider: MockRouteProvider(),
                store: MockProgressStore(),
                calculator: ProgressCalculator(),
                celebrationRules: [NodeCrossedRule()],
                modelContext: container.mainContext
            )
        } catch {
            fatalError("Preview ModelContainer 创建失败: \(error)")
        }
    }
}