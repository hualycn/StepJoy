// 首页标题、目标与旅程信息，和线路页共享位置计算。
// 依赖 SwiftUI 和当前页面的展示数据。
// 由上层页面提供数据与操作。

import SwiftUI

struct HomeViewModel {
    let main: MainViewModel
    let companion: Companion?
    let companionDistance: Double

    var route: Route? { main.journey.currentRoute }
    var segment: SegmentDisplayItem? { main.journey.segment }
    var dailyStepGoal: Int { main.state?.effectiveGoal() ?? 6000 }
    var todaySteps: Int { main.activity.todaySteps }
    var todayDistance: Double { main.activity.todayDistance }
    var todayDataFresh: Bool { main.activity.hasFreshTodayData }
    var isLoading: Bool { main.isLoading }
    var lastSyncAt: Date? { main.activity.todayReadAt }
    var userTotalDistance: Double { main.journey.currentProgress?.totalDistance ?? 0 }
    var nodes: [NodeDisplayItem] { main.journey.displayModel?.nodes ?? [] }
    var routeProgress: Double { main.journey.overallProgressFraction }
    var todayStepsText: String {
        guard !isLoading, todayDataFresh else { return "—" }
        return "\(Formatters.steps(todaySteps)) 步"
    }

    var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        switch hour {
        case 5..<12: return "早上好"
        case 12..<18: return "下午好"
        default: return "晚上好"
        }
    }

    var dailyQuote: String {
        DailyQuote.quote()
    }

    var greetingHeadline: String {
        if isLoading { return "正在读取今天的步数…" }
        if routeProgress >= 1 {
            return "这条线路走完了"
        }
        if goalReached {
            return "今日目标已达成，走得很漂亮"
        }
        if todaySteps == 0 {
            return "今天也走一走吧"
        }
        return dailyQuote
    }

    var goalProgress: Double {
        guard dailyStepGoal > 0 else { return 0 }
        return min(Double(todaySteps) / Double(dailyStepGoal), 1.0)
    }

    var goalReached: Bool {
        dailyStepGoal > 0 && todaySteps >= dailyStepGoal
    }

}
