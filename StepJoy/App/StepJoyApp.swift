// 启动时装配数据库、线路与后台观察。
// 依赖 AppDatabase 和 AppEnvironment，启动失败时保留原库。
// 系统应用入口。

import SwiftUI
import SwiftData
import OSLog

@main
struct StepJoyApp: App {
    private let environment: AppEnvironment?

    init() {
        guard !AppEnvironment.unitTestHost else {
            environment = nil
            return
        }
        let simulated = AppEnvironment.isTesting
        let logger = Logger(subsystem: "cn.hualy.app.StepJoy", category: "startup")
        do {
            environment = try Self.makeEnvironment(inMemory: simulated, simulated: simulated)
        } catch {
            logger.error("本地数据库初始化失败：\(error.localizedDescription)")
            AppDiagnostics.markStorageFallback(reason: error.localizedDescription)
            environment = try? Self.makeEnvironment(inMemory: true, simulated: simulated)
        }
        environment?.startHealthObservation()
    }

    private static func makeEnvironment(inMemory: Bool, simulated: Bool) throws -> AppEnvironment {
        let database = try AppDatabase.make(inMemory: inMemory)
        try SeedDataImporter.seedIfNeeded(context: database.mainContext)
        return AppEnvironment(database: database, simulated: simulated)
    }

    var body: some Scene {
        WindowGroup {
            if let environment {
                RootTabView(coordinator: environment.coordinator)
                    .modelContainer(environment.database)
                    .appAppearance()
            } else if AppEnvironment.unitTestHost {
                Color.clear
            } else {
                ContentUnavailableView("无法打开本地数据", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text("请检查设备剩余空间，关闭步里后再打开。"))
            }
        }
    }
}

#Preview {
    if let database = try? AppDatabase.make(inMemory: true) {
        let _ = try? SeedDataImporter.seedIfNeeded(context: database.mainContext)
        let environment = AppEnvironment(database: database, simulated: true)
        RootTabView(coordinator: environment.coordinator).modelContainer(database)
    } else {
        Text("无法创建预览数据库")
    }
}
