// 主界面的加载状态、授权提示和各页共享的展示数据。
// 依赖 DailyActivityService、RouteProgressService。
// 由 JourneySyncCoordinator 更新，视图只读取状态。

import Foundation
import Observation

@MainActor @Observable
final class MainViewModel {
    let activity: DailyActivityService
    let journey: RouteProgressService
    var state: AppState?
    var errorMessage: String?
    var authorizationDenied = false
    var isLoading = true
    var overtakeEvent: OvertakeEvent?

    var hasCompletedOnboarding: Bool { state?.hasCompletedOnboarding == true }
    var needsHealthGuidance: Bool { authorizationDenied || activity.noVisibleData }

    init(activity: DailyActivityService, journey: RouteProgressService) {
        self.activity = activity
        self.journey = journey
    }

    func report(_ error: Error) {
        if let health = error as? HealthError, health == .authorizationDenied || health == .dataUnavailable {
            authorizationDenied = true
        } else {
            errorMessage = error.localizedDescription
        }
    }
}
