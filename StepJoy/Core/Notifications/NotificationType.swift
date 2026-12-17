// 八类提醒的开关、标题与默认值。
// 使用本地偏好保存，设置和排期共用同一份定义。
// 供 NotificationScheduler 和 ReminderToggle 使用。

import Foundation

enum NotificationType: String, CaseIterable {
    case companionOvertakes    // 被伙伴超越
    case longNoExercise        // 久未运动
    case eveningGoal           // 晚间目标提醒 20:00
    case morningWakeup         // 早晨唤醒
    case companionReachNode    // 伙伴到达节点
    case longTimeNoOpen        // 久未打开 3 天
    case routeFinish           // 线路完成
    case dailyReview           // 每日回顾 22:00

    var title: String {
        switch self {
        case .companionOvertakes: return "伙伴超过你了！"
        case .longNoExercise: return "起来走走？"
        case .eveningGoal: return "今日目标提醒"
        case .morningWakeup: return "早安，新的一天"
        case .companionReachNode: return "伙伴到达新节点"
        case .longTimeNoOpen: return "好久不见"
        case .routeFinish: return "线路完成！"
        case .dailyReview: return "今日运动回顾"
        }
    }

    var defaultEnabled: Bool {
        switch self {
        case .companionOvertakes: return true
        case .longNoExercise: return true
        case .eveningGoal: return true
        case .morningWakeup: return false
        case .companionReachNode: return false
        case .longTimeNoOpen: return true
        case .routeFinish: return true
        case .dailyReview: return false
        }
    }

    /// 对应 SettingsView 的 @AppStorage 开关键（UserDefaults）。
    var settingsKey: String {
        switch self {
        case .companionOvertakes: return "notifyOvertake"
        case .longNoExercise: return "notifyNoExercise"
        case .eveningGoal: return "notifyEvening"
        case .morningWakeup: return "notifyMorning"
        case .companionReachNode: return "notifyNode"
        case .longTimeNoOpen: return "notifyLongTimeNoOpen"
        case .routeFinish: return "notifyFinish"
        case .dailyReview: return "notifyDailyReview"
        }
    }

    /// 该类通知当前是否开启：读用户设置，未设置过时使用默认值。
    var isEnabled: Bool {
        if let object = UserDefaults.standard.object(forKey: settingsKey) {
            return object as? Bool ?? defaultEnabled
        }
        return defaultEnabled
    }
}
