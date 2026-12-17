// 集中装配数据库、健康查询、行程同步和伙伴服务。
// 依赖 SwiftData。预览和测试可注入健康数据源。
// 在 AppEnvironment 启动时创建一次。

import SwiftData

struct AppContainer {
    let modelContext: ModelContext
    let health: HealthDataProvider
    var notifications: NotificationScheduling? = nil

    func makeCoordinator() -> JourneySyncCoordinator {
        let activity = DailyActivityService(health: health, context: modelContext)
        let journey = RouteProgressService(
            store: SwiftDataProgressStore(context: modelContext),
            provider: SwiftDataRouteProvider(context: modelContext),
            calculator: ProgressCalculator(),
            celebrationRules: [NodeCrossedRule()]
        )
        return JourneySyncCoordinator(
            viewModel: MainViewModel(activity: activity, journey: journey),
            health: health,
            companionService: CompanionProgressService(notifications: notifications),
            modelContext: modelContext
        )
    }
}
