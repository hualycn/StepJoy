//
//  StepJoyApp.swift
//  StepJoy
//
//  职责：应用入口，装配 SwiftData 容器并在首次启动时写入内置线路种子。
//  依赖：SwiftData（5 个 @Model）、SeedDataImporter。
//  被谁使用：系统（@main）。
//

import SwiftUI
import SwiftData

@main
struct StepJoyApp: App {
    let sharedModelContainer: ModelContainer

    init() {
        let schema = Schema([
            RouteNode.self,
            Route.self,
            RouteSegment.self,
            RouteProgress.self,
            AppState.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            sharedModelContainer = try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }

        do {
            try SeedDataImporter.seedIfNeeded(context: sharedModelContainer.mainContext)
        } catch {
            print("StepJoy seed failed: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(sharedModelContainer)
    }
}