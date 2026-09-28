//
//  ContentView.swift
//  StepJoy
//
//  职责：主界面容器，装配 AppContainer 生成 MainViewModel 与伙伴服务并渲染底部 Tab。
//  依赖：AppContainer、MainViewModel、CompanionProgressService、RootTabView、SwiftData（modelContext）。
//  被谁使用：StepJoyApp。
//

import SwiftUI
import SwiftData

struct ContentView: View {
    /// App 层装配好的依赖（后台投递需要在界面出现前就完成装配，见 AppEnvironment）。
    /// nil 时回退到"界面内懒装配"，仅供 Preview / 单测使用。
    var environment: AppEnvironment? = nil

    @Environment(\.modelContext) private var modelContext
    @State private var fallbackEnvironment: AppEnvironment?

    var body: some View {
        Group {
            if let resolved = environment ?? fallbackEnvironment {
                RootTabView(
                    viewModel: resolved.viewModel,
                    companionService: resolved.companionService,
                    coordinator: resolved.coordinator
                )
            } else {
                ProgressView()
                    .task {
                        let built = AppEnvironment(modelContext: modelContext)
                        built.startHealthObservation()
                        fallbackEnvironment = built
                    }
            }
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [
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
        ], inMemory: true)
}
