//
//  StepJoyApp.swift
//  StepJoy
//
//  职责：应用入口，装配 SwiftData 容器并在首次启动时写入内置线路种子。
//  依赖：SwiftData（10 个 @Model）、SeedDataImporter。
//  被谁使用：系统（@main）。
//

import SwiftUI
import SwiftData
import OSLog

private let appLogger = Logger(subsystem: "cn.hualy.app.StepJoy", category: "app")

@main
struct StepJoyApp: App {
    let sharedModelContainer: ModelContainer
    /// App 级依赖：在 App 启动时就装配好（而不是等界面出现），
    /// 这样健康数据后台投递唤醒时也已经有实例在监听、收尾链路也已经挂好。
    @State private var environment: AppEnvironment

    init() {
        let schema = Schema([
            RouteNode.self,
            Route.self,
            RouteSegment.self,
            RouteProgress.self,
            AppState.self,
            Companion.self,
            CompanionRouteProgress.self,
            OvertakeEvent.self,
            CompanionDiary.self,
            DailyStepRecord.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        // 持久化容器创建失败（例如迁移异常）时降级为内存容器：
        // 宁可丢失本地进度让用户能打开 App，也不要直接闪退。
        do {
            sharedModelContainer = try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            appLogger.error("持久化容器创建失败，降级为内存容器: \(error.localizedDescription, privacy: .public)")
            // 让界面能告诉用户"这次的数据不会保存"，而不是默默变空。
            AppDiagnostics.markStorageFallback(reason: error.localizedDescription)
            let memoryConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            do {
                sharedModelContainer = try ModelContainer(for: schema, configurations: [memoryConfiguration])
            } catch {
                fatalError("Could not create even an in-memory ModelContainer: \(error)")
            }
        }

        do {
            try SeedDataImporter.seedIfNeeded(context: sharedModelContainer.mainContext)
        } catch {
            appLogger.error("内置线路种子写入失败: \(error.localizedDescription, privacy: .public)")
        }

        // 启动即装配并开始监听健康数据（含后台投递注册）。
        // 只注册观察查询，不会触发任何授权弹窗；真正的取数仍然遵守"用户明确授权后"的既有流程。
        let environment = AppEnvironment(modelContext: sharedModelContainer.mainContext)
        environment.startHealthObservation()
        _environment = State(initialValue: environment)
    }

    var body: some Scene {
        WindowGroup {
            ContentView(environment: environment)
                // 外观设置（浅色/深色/跟随系统）。sheet / fullScreenCover 里的内容还要各自
                // 再贴一次 .appAppearance()，否则已经打开的表单不会跟随变化（原因见 AppAppearance.swift）。
                .appAppearance()
        }
        .modelContainer(sharedModelContainer)
    }
}
