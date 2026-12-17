//
//  AppEnvironment.swift
//  StepJoy
//
//  职责：App 级依赖装配（MainViewModel / CompanionProgressService / JourneySyncCoordinator）。
//       在 App 启动时一次装配，而不是等界面出现——健康数据后台投递唤醒时界面可能根本不出现，
//       但监听与收尾链路必须已经就绪，否则唤醒等于没唤醒。
//  依赖：AppContainer、MainViewModel、CompanionProgressService、JourneySyncCoordinator、SwiftData。
//  被谁使用：StepJoyApp（启动即装配并注入）、ContentView（Preview 兜底懒装配）。
//

import Foundation
import SwiftData

@MainActor
struct AppEnvironment {
    let viewModel: MainViewModel
    let companionService: CompanionProgressService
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

    init(modelContext: ModelContext, simulated: Bool = false) {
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
        let container = AppContainer(modelContext: modelContext, health: health)
        let viewModel = container.makeMainViewModel()
        let companionService = container.makeCompanionService()
        let coordinator = JourneySyncCoordinator(
            viewModel: viewModel,
            companionService: companionService,
            modelContext: modelContext
        )
        // 后台投递唤醒时界面可能没有出现：把收尾链路挂在健康数据监听回调上，
        // 保证"唤醒 → 同步 → 收尾（线路进度 / 伙伴差距 / 组件快照）"整条跑通。
        coordinator.bindBackgroundSync()

        self.viewModel = viewModel
        self.companionService = companionService
        self.coordinator = coordinator
    }

    /// App 启动即开始监听健康数据（含后台投递注册）。
    /// 与授权无关：未授权时观察查询不会回调，授权后由现有同步流程自动接管。
    func startHealthObservation() {
        viewModel.startObserving()
    }
}
