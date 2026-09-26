//
//  NotificationScheduler.swift
//  StepJoy
//
//  职责：本地通知调度器（8 类通知：被超越/久未运动/晚间目标/早晨唤醒/伙伴到达节点/久未打开/线路完成/每日回顾），
//       发送前按 SettingsView 的通知开关过滤，并提供久未运动/久未打开的活动检测入口。
//  依赖：UserNotifications、Foundation（UserDefaults）。
//  被谁使用：RootTabView、SettingsView、CompanionProgressService。
//

import Foundation
import OSLog
import UserNotifications

/// 通知调度日志（文件级常量，便于在回调闭包中直接使用）。
private let notificationLogger = Logger(subsystem: "cn.hualy.app.StepJoy", category: "notifications")

/// 通知类型。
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
        case .longNoExercise: return "好久没运动了"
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

/// 本地通知调度器。
///
/// 为什么是单例：通知权限、待调度队列、通知中心代理（`UNUserNotificationCenterDelegate`）
/// 在系统层面就是进程级唯一资源，且它不持有任何可替换的外部依赖（无网络、无存储），
/// 因此按项目规则「单例需有强理由」在此保留，并集中通过 `shared` 访问。
final class NotificationScheduler: NSObject, UNUserNotificationCenterDelegate {

    static let shared = NotificationScheduler()

    private let center = UNUserNotificationCenter.current()

    /// 请求通知权限。
    func requestAuthorization() {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if granted {
            }
        }
        center.delegate = self
    }

    /// 调度定时通知（晚间目标、早晨唤醒、每日回顾）。
    func scheduleDailyNotifications(dailyStepGoal: Int) {
        // 晚间目标提醒 20:00
        scheduleDailyNotification(
            type: .eveningGoal,
            hour: 20,
            minute: 0,
            body: "今天走了多少步了？距离目标 \(dailyStepGoal) 步还差一点，加油！"
        )

        // 早晨唤醒 8:00
        scheduleDailyNotification(
            type: .morningWakeup,
            hour: 8,
            minute: 0,
            body: "早安！新的一天，从走路开始吧～"
        )

        // 每日回顾 22:00
        scheduleDailyNotification(
            type: .dailyReview,
            hour: 22,
            minute: 0,
            body: "今天的运动数据已生成，来看看吧！"
        )
    }

    /// 发送即时通知（被超越、到达节点、线路完成等），按用户开关过滤。
    func sendInstantNotification(type: NotificationType, body: String) {
        guard type.isEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = type.title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "\(type.rawValue)_\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        center.add(request) { error in
            if let error {
                notificationLogger.error("即时通知发送失败(\(type.rawValue, privacy: .public)): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// 取消某类通知：既包含定时的（identifier == rawValue），也包含已排队的即时通知（identifier == rawValue_UUID）。
    func cancelNotifications(type: NotificationType) {
        let prefix = "\(type.rawValue)_"
        center.removePendingNotificationRequests(withIdentifiers: [type.rawValue])
        center.getPendingNotificationRequests { requests in
            let pendingIDs = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
            guard !pendingIDs.isEmpty else { return }
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: pendingIDs)
        }
    }

    /// 取消所有通知。
    func cancelAll() {
        center.removeAllPendingNotificationRequests()
    }

    // MARK: - 活动检测通知

    /// 久未运动提醒：今天步数为 0 且已过 12 点时提示一次（每天最多一次）。
    func checkActivityNotifications(todaySteps: Int) {
        guard NotificationType.longNoExercise.isEnabled else { return }
        guard todaySteps == 0 else { return }
        guard Calendar.current.component(.hour, from: .now) >= 12 else { return }

        let today = Calendar.current.startOfDay(for: .now)
        if let lastNotified = UserDefaults.standard.object(forKey: "lastNotifyLongNoExercise") as? Date,
           lastNotified >= today {
            return
        }

        UserDefaults.standard.set(Date.now, forKey: "lastNotifyLongNoExercise")
        sendInstantNotification(type: .longNoExercise, body: "今天还没走一步，起来活动活动吧～")
    }

    /// 久未打开提醒：距上次打开满 3 天时提示一次（每次启动记录打开时间）。
    func checkLongTimeNoOpen() {
        let calendar = Calendar.current
        let previousOpen = UserDefaults.standard.object(forKey: "lastOpenDate") as? Date
        // 先记录本次打开时间，供下次启动对比。
        UserDefaults.standard.set(Date.now, forKey: "lastOpenDate")

        guard NotificationType.longTimeNoOpen.isEnabled else { return }
        guard let previousOpen else { return }
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: previousOpen),
            to: calendar.startOfDay(for: .now)
        ).day ?? 0
        guard days >= 3 else { return }

        sendInstantNotification(type: .longTimeNoOpen, body: "好久不见！你的伙伴还在线路上等你，快回去看看吧～")
    }

    // MARK: - Private

    private func scheduleDailyNotification(type: NotificationType, hour: Int, minute: Int, body: String) {
        // 先移除旧的
        center.removePendingNotificationRequests(withIdentifiers: [type.rawValue])

        guard type.isEnabled else { return }

        var dateComponents = DateComponents()
        dateComponents.hour = hour
        dateComponents.minute = minute

        let content = UNMutableNotificationContent()
        content.title = type.title
        content.body = body
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(
            identifier: type.rawValue,
            content: content,
            trigger: trigger
        )
        center.add(request) { error in
            if let error {
                notificationLogger.error("定时通知调度失败(\(type.rawValue, privacy: .public)): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
