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
        // 先挂上 delegate，保证 App 在前台时通知也能以横幅形式出现。
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            // 授权结果由系统记录；被拒绝时 SettingsView 会引导用户去系统设置开启，这里无需额外处理。
        }
    }

    /// 调度定时通知（晚间目标、早晨唤醒、每日回顾）。
    func scheduleDailyNotifications(dailyStepGoal: Int) {
        // 晚间目标提醒 20:00：按天滚动排期，达标当天可单独撤销（见 scheduleEveningGoalReminders）。
        scheduleEveningGoalReminders(dailyStepGoal: dailyStepGoal)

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
            body: "今天走了多少？来看看你在线路上的新位置～"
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

    /// 「今天还没动起来」提醒的触发时刻（本地时间每天 12:30）。
    private static let noExerciseHour = 12
    private static let noExerciseMinute = 30
    /// 滚动排期天数：每次 App 打开/回前台把未来 N 天的提醒一次排好，
    /// 让"今天没动、明天也没动"这类连续不活跃能在不打开 App 时也收到提醒。
    /// （用户活跃时不排期，见 `scheduleNoExerciseReminders` 的 looksInactive 条件；
    /// 完全不开 App 的长期沉默由「久未打开」提醒兜底。）
    private static let noExerciseRollingDays = 7
    /// 晚间目标提醒的触发时刻（本地时间每天 20:00）。
    private static let eveningGoalHour = 20
    private static let eveningGoalMinute = 0
    /// 晚间目标提醒的滚动排期天数，与「久未运动」保持一致。
    private static let eveningGoalRollingDays = 7

    private static let dayKeyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd"
        return formatter
    }()

    private func noExerciseIdentifier(for day: Date) -> String {
        "\(NotificationType.longNoExercise.rawValue)_\(Self.dayKeyFormatter.string(from: day))"
    }

    /// 从 `day` 起连续 `days` 天的「久未运动」提醒标识（用于批量撤销未来几天的排期）。
    private func noExerciseIdentifiers(from day: Date, days: Int) -> [String] {
        let calendar = Calendar.current
        return (0..<days).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: day).map(noExerciseIdentifier(for:))
        }
    }

    private func eveningGoalIdentifier(for day: Date) -> String {
        "\(NotificationType.eveningGoal.rawValue)_\(Self.dayKeyFormatter.string(from: day))"
    }

    /// 从 `day` 起连续 `days` 天的晚间目标提醒标识。
    private func eveningGoalIdentifiers(from day: Date, days: Int) -> [String] {
        let calendar = Calendar.current
        return (0..<days).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: day).map(eveningGoalIdentifier(for:))
        }
    }

    /// 滚动排期「久未运动」提醒：未来 7 天每天 12:30 各排一条（一天一条，可单独取消）。
    ///
    /// 为什么需要滚动排期：本地通知无法读取 HealthKit，App 在后台时也无从判断今天是否已经走过路。
    /// 排期条件因此收紧为「看起来不活跃」：今天还没有已知步数，且昨天也没走过路。
    /// 这样能避免"白天走了一万步、只是没打开 App，却在 12:30 被通知没动起来"这种误报
    /// （昨天走过路说明用户大概率是个活跃用户，今天不需要默认打扰）。
    /// 文案同样不做出事实断言；App 一旦知道今天走过路了，`checkActivityNotifications` 会撤掉排期。
    /// - Parameter yesterdaySteps: 用户昨天步数；nil 表示未知（按不活跃处理）。
    func scheduleNoExerciseReminders(todaySteps: Int, yesterdaySteps: Int?) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let isEnabled = NotificationType.longNoExercise.isEnabled
        let looksInactive = todaySteps == 0 && (yesterdaySteps ?? 0) <= 0

        // 先清掉旧的排期：既保证重复调用幂等，也保证用户变活跃时能撤销未来几天的提醒。
        for identifier in noExerciseIdentifiers(from: today, days: Self.noExerciseRollingDays) {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
        }

        guard isEnabled, looksInactive else { return }

        for offset in 0..<Self.noExerciseRollingDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            guard let fireDate = calendar.date(
                bySettingHour: Self.noExerciseHour,
                minute: Self.noExerciseMinute,
                second: 0,
                of: day
            ), fireDate > .now else { continue }

            let content = UNMutableNotificationContent()
            content.title = NotificationType.longNoExercise.title
            content.body = "起来走两步？线路上还有很多风景等着你。"
            content.sound = .default

            var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            components.second = 0
            let request = UNNotificationRequest(
                identifier: noExerciseIdentifier(for: day),
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            )
            center.add(request) { error in
                if let error {
                    notificationLogger.error(
                        "久未运动提醒排期失败(\(self.noExerciseIdentifier(for: day), privacy: .public)): \(error.localizedDescription, privacy: .public)"
                    )
                }
            }
        }
    }

    /// 久未运动提醒的状态同步（App 打开 / 回前台时调用）。
    ///
    /// 已知今天走过路时，把今天与未来几天的排期一起撤掉——否则会出现"走了一万步还收到没动起来"。
    /// 未来几天的排期会在下一次「看起来不活跃」时（例如次日打开 App 且今天没走）重新补上；
    /// 若用户此后一直不打开 App，则不再补排——那种长期沉默由「久未打开」（满 3 天）提醒兜底，
    /// 代价是不再对"每天都会走路、只是没打开 App"的用户做出"没动起来"的误判。
    /// 提醒的投递完全交给 `scheduleNoExerciseReminders` 的按天排期，这里不再额外发即时通知。
    func checkActivityNotifications(todaySteps: Int) {
        guard todaySteps > 0 else { return }
        let today = Calendar.current.startOfDay(for: .now)
        center.removePendingNotificationRequests(
            withIdentifiers: noExerciseIdentifiers(from: today, days: Self.noExerciseRollingDays)
        )
    }

    // MARK: - 晚间目标提醒

    /// 晚间目标提醒：按天滚动排期（每天 20:00 一条），而不是一条「每天重复」的请求。
    ///
    /// 为什么不用 repeats：本地通知读不到 HealthKit，无法在触发时判断今天是否已达标，
    /// 一条重复请求会让"今天已达标的用户"照样收到提醒。拆成一天一条后，App 只要在 20:00 前
    /// 知道今天已达标，就能单独撤掉当天那条（见 `cancelTodayEveningGoalReminderIfMet`）。
    /// 文案也不再断言"还差一点"——那多半是错的，只说"打开看看离目标还有多远"。
    func scheduleEveningGoalReminders(dailyStepGoal: Int) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let isEnabled = NotificationType.eveningGoal.isEnabled

        // 清掉旧版「每天重复」的排期，避免与新排期重复提醒。
        center.removePendingNotificationRequests(withIdentifiers: [NotificationType.eveningGoal.rawValue])
        for identifier in eveningGoalIdentifiers(from: today, days: Self.eveningGoalRollingDays) {
            center.removePendingNotificationRequests(withIdentifiers: [identifier])
        }

        guard isEnabled else { return }

        for offset in 0..<Self.eveningGoalRollingDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            guard let fireDate = calendar.date(
                bySettingHour: Self.eveningGoalHour,
                minute: Self.eveningGoalMinute,
                second: 0,
                of: day
            ), fireDate > .now else { continue }

            let content = UNMutableNotificationContent()
            content.title = NotificationType.eveningGoal.title
            content.body = "今天走了多少步了？打开看看离 \(dailyStepGoal) 步的目标还有多远，加油！"
            content.sound = .default

            var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            components.second = 0
            let request = UNNotificationRequest(
                identifier: eveningGoalIdentifier(for: day),
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            )
            center.add(request) { error in
                if let error {
                    notificationLogger.error(
                        "晚间目标提醒排期失败(\(self.eveningGoalIdentifier(for: day), privacy: .public)): \(error.localizedDescription, privacy: .public)"
                    )
                }
            }
        }
    }

    /// 已知今天达标时，撤掉今天的晚间目标提醒。
    ///
    /// 本地通知读不到 HealthKit，只能在 App 打开/回前台知道今日步数时把当天那条撤掉；
    /// 已经触发过的那条无法收回（用户那时确实还没达标）。
    func cancelTodayEveningGoalReminderIfMet(dailyStepGoal: Int, todaySteps: Int) {
        guard dailyStepGoal > 0, todaySteps >= dailyStepGoal else { return }
        let today = Calendar.current.startOfDay(for: .now)
        center.removePendingNotificationRequests(withIdentifiers: [eveningGoalIdentifier(for: today)])
    }

    /// 「上次打开 App 的时间」的持久化键。
    private static let lastOpenDateKey = "lastOpenDate"

    /// 记录本次打开（或回到前台）的时间。
    ///
    /// 必须与 `checkLongTimeNoOpen()` 分开：后者只在冷启动时判断"是不是好久没打开"，
    /// 而回前台也要刷新时间戳——否则用户连续几天一直用 App（只是没杀进程），
    /// 下次冷启动仍会按"几天没打开"误发「好久不见」。
    func recordOpenDate() {
        UserDefaults.standard.set(Date.now, forKey: Self.lastOpenDateKey)
    }

    /// 久未打开提醒：距上次打开满 3 天时提示一次（每次冷启动记录打开时间）。
    func checkLongTimeNoOpen() {
        let calendar = Calendar.current
        let previousOpen = UserDefaults.standard.object(forKey: Self.lastOpenDateKey) as? Date
        // 先记录本次打开时间，供下次启动对比。
        recordOpenDate()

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
