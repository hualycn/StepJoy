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
    @Environment(\.modelContext) private var modelContext
    @State private var viewModel: MainViewModel?
    @State private var companionService: CompanionProgressService?

    var body: some View {
        Group {
            if let viewModel, let companionService {
                RootTabView(viewModel: viewModel, companionService: companionService)
            } else {
                ProgressView()
                    .task {
                        let container = AppContainer(modelContext: modelContext)
                        viewModel = container.makeMainViewModel()
                        companionService = container.makeCompanionService()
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
