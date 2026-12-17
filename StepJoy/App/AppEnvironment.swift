// 管理应用生命周期内的数据库和同步协调器。
// 依赖 SwiftData，预览和 UI 测试使用独立的内存数据库。
// 由 StepJoyApp 在创建界面前装配。

import Foundation
import SwiftData

@MainActor
struct AppEnvironment {
    let database: ModelContainer
    let coordinator: JourneySyncCoordinator

    static var unitTestHost: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            && !ProcessInfo.processInfo.arguments.contains("-uiTesting")
        #else
        false
        #endif
    }

    static var isTesting: Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        return unitTestHost || arguments.contains("-uiTesting") || arguments.contains("-uiDebugScreen")
        #else
        return false
        #endif
    }

    init(database: ModelContainer, simulated: Bool) {
        self.database = database
        let health: HealthDataProvider
        #if DEBUG
        if simulated {
            let mock = MockHealthDataProvider()
            mock.totalSteps = 4200
            mock.totalDistance = 2940
            health = mock
        } else {
            health = HealthKitManager()
        }
        #else
        health = HealthKitManager()
        #endif
        let container = AppContainer(modelContext: database.mainContext, health: health,
                                     notifications: simulated ? nil : NotificationScheduler())
        coordinator = container.makeCoordinator()
        if !simulated && !AppDiagnostics.isStorageDegraded {
            coordinator.publishWidget = { WidgetRefresher.update($0, force: $1) }
        }
    }

    /// App 启动即开始监听健康数据（含后台投递注册）。
    /// 与授权无关：未授权时观察查询不会回调，授权后由现有同步流程自动接管。
    func startHealthObservation() {
        coordinator.startObserving()
    }
}
