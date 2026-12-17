// 展示应用入口及预览。
// 依赖 AppEnvironment，预览使用独立内存库。
// 由 StepJoyApp 创建。

import SwiftUI
import SwiftData

struct ContentView: View {
    let environment: AppEnvironment

    var body: some View {
        RootTabView(viewModel: environment.viewModel,
                    companionService: environment.companionService,
                    coordinator: environment.coordinator)
    }
}

#Preview {
    let database = try! AppDatabase.make(inMemory: true)
    let environment = AppEnvironment(modelContext: database.mainContext, simulated: true)
    ContentView(environment: environment)
        .modelContainer(database)
        .task { try? SeedDataImporter.seedIfNeeded(context: database.mainContext) }
}
