// 生成和更新本地提醒。排期与系统调用分离，支持固定时间验证。
// 依赖 UserNotifications 和 NotificationType。
// 由行程协调器和伙伴事件服务使用。

import Foundation
import OSLog
import UserNotifications

@MainActor
protocol NotificationScheduling {
    func requestAuthorization()
    func reschedule(goal: Int, standardGoal: Int, today: Int, yesterday: Int?)
    func reconcile(goal: Int, today: Int)
    func sendInstantNotification(type: NotificationType, body: String)
}

struct ReminderPlan {
    let now: Date
    var calendar: Calendar = .current

    struct Reminder {
        let id: String
        let type: NotificationType
        let body: String
        let date: DateComponents
        let repeating: Bool
    }

    private func identifier(_ type: NotificationType, day: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return "\(type.rawValue)_\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    private var days: [Date] {
        let today = calendar.startOfDay(for: now)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    var scheduledIDs: [String] {
        [.morningWakeup, .dailyReview, NotificationType.longTimeNoOpen].map(\.rawValue)
            + days.flatMap { [identifier(.eveningGoal, day: $0), identifier(.longNoExercise, day: $0)] }
    }

    func cancellations(goal: Int, today: Int) -> [String] {
        var result = today > 0 ? days.map { identifier(.longNoExercise, day: $0) } : []
        if today >= goal { result.append(identifier(.eveningGoal, day: now)) }
        return result
    }

    func reminders(goal: Int, standardGoal: Int? = nil, today: Int, yesterday: Int?, enabled: (NotificationType) -> Bool) -> [Reminder] {
        var result: [Reminder] = []
        func daily(_ type: NotificationType, hour: Int, message: String) {
            guard enabled(type) else { return }
            result.append(.init(id: type.rawValue, type: type, body: message,
                                date: DateComponents(hour: hour, minute: 0), repeating: true))
        }
        func once(_ type: NotificationType, id: String, date: Date?, message: String) {
            guard let date, date > now, enabled(type) else { return }
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            result.append(.init(id: id, type: type, body: message, date: parts, repeating: false))
        }
        daily(.morningWakeup, hour: 8, message: "早安！新的一天，从走路开始吧～")
        daily(.dailyReview, hour: 22, message: "今天走了多少？来看看你在线路上的新位置～")
        once(.longTimeNoOpen, id: NotificationType.longTimeNoOpen.rawValue,
             date: calendar.date(byAdding: .day, value: 3, to: now),
             message: "好久不见！你的伙伴还在线路上等你，快回去看看吧～")
        for day in days {
            if today == 0 && (yesterday ?? 0) <= 0 {
                once(.longNoExercise, id: identifier(.longNoExercise, day: day),
                     date: calendar.date(bySettingHour: 12, minute: 30, second: 0, of: day),
                     message: "起来走两步？线路上还有很多风景等着你。")
            }
            let dayGoal = calendar.isDate(day, inSameDayAs: now) ? goal : (standardGoal ?? goal)
            if today < goal || !calendar.isDate(day, inSameDayAs: now) {
                once(.eveningGoal, id: identifier(.eveningGoal, day: day),
                     date: calendar.date(bySettingHour: 20, minute: 0, second: 0, of: day),
                     message: "今天走了多少步了？打开看看离 \(dayGoal) 步的目标还有多远，加油！")
            }
        }
        return result
    }
}

final class NotificationScheduler: NSObject, NotificationScheduling, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private var requested = false

    func requestAuthorization() {
        guard !requested else { return }
        requested = true
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func reschedule(goal: Int, standardGoal: Int, today: Int, yesterday: Int?) {
        let plan = ReminderPlan(now: .now)
        center.removePendingNotificationRequests(withIdentifiers: plan.scheduledIDs)
        for item in plan.reminders(goal: goal, standardGoal: standardGoal, today: today, yesterday: yesterday, enabled: { $0.isEnabled }) {
            let trigger = UNCalendarNotificationTrigger(dateMatching: item.date, repeats: item.repeating)
            add(item.type, id: item.id, body: item.body, trigger: trigger)
        }
    }

    func reconcile(goal: Int, today: Int) {
        let ids = ReminderPlan(now: .now).cancellations(goal: goal, today: today)
        if !ids.isEmpty { center.removePendingNotificationRequests(withIdentifiers: ids) }
    }

    func sendInstantNotification(type: NotificationType, body: String) {
        guard type.isEnabled else { return }
        add(type, id: type.rawValue + "_" + UUID().uuidString, body: body, trigger: nil)
    }

    private func add(_ type: NotificationType, id: String, body: String, trigger: UNNotificationTrigger?) {
        let content = UNMutableNotificationContent()
        content.title = type.title
        content.body = body
        content.sound = .default
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { error in
            if let error {
                Logger(subsystem: "cn.hualy.app.StepJoy", category: "notifications")
                    .error("提醒排期失败：\(error.localizedDescription)")
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
