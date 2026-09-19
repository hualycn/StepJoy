//
//  ContentView.swift
//  StepJoy
//
//  职责：主界面容器，装配 AppContainer 生成 MainViewModel 并渲染主界面。
//  依赖：AppContainer、MainViewModel、MainScreen、SwiftData（modelContext）。
//  被谁使用：StepJoyApp。
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var viewModel: MainViewModel?

    var body: some View {
        Group {
            if let viewModel {
                MainScreen(viewModel: viewModel)
            } else {
                ProgressView()
                    .task {
                        viewModel = AppContainer(modelContext: modelContext).makeMainViewModel()
                    }
            }
        }
    }
}

#Preview {
    MainScreen(viewModel: AppContainer.makePreviewViewModel())
}