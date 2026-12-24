import Foundation
import SwiftData

@Model
final class TravelProfile {
    @Attribute(.unique) var key = "travel"
    var since: Date
    var baseline: Double
    var meters: Double
    var points = 0
    var pairedDays = 0

    init(since: Date, baseline: Double) {
        self.since = since
        self.baseline = baseline
        self.meters = baseline
    }
}

@Model
final class TravelDay {
    @Attribute(.unique) var day: String
    var week: String
    var goal: Int
    var steps: Int?
    var active = false
    var reached = false
    var traveled = false
    var paired = false
    var interacted = false
    var weeklyBonus = false
    var needsActivity = false

    init(day: String, goal: Int) {
        self.day = day
        self.week = TravelCalendar.monday(day)
        self.goal = goal
    }

    var points: Int {
        (interacted ? 1 : 0) + (paired ? (reached ? 8 : 5) : 0) + (weeklyBonus ? 10 : 0)
    }
}

@Model
final class TravelLetter {
    @Attribute(.unique) var key: String
    var sender: String
    var name: String
    var date: Date
    var title: String
    var message: String
    var opened = false

    init(key: String, companion: Companion, date: Date, title: String, message: String) {
        self.key = key
        self.sender = companion.typeRaw
        self.name = companion.name
        self.date = date
        self.title = title
        self.message = message
    }
}

// 已结算的日期用固定公历字符串做运算，旅行后换时区也不会改变周次。
enum TravelCalendar {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    static func date(_ day: String, local: Bool = false) -> Date? {
        let p = day.split(separator: ".").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        var cal = calendar
        if local { cal.timeZone = .current }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    static func offset(_ day: String) -> Int {
        guard let date = date(day) else { return 0 }
        return (calendar.component(.weekday, from: date) + 5) % 7
    }

    static func monday(_ day: String) -> String {
        guard let date = date(day), let first = calendar.date(byAdding: .day, value: -offset(day), to: date)
        else { return day }
        let p = calendar.dateComponents([.year, .month, .day], from: first)
        return String(format: "%04d.%02d.%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
    }
}

struct TravelWeek {
    struct Challenge: Identifiable {
        let id: String
        let symbol: String
        let count: Int
        let target: Int
        var done: Bool { count >= target }
    }
    let monday: String
    let tasks: [Challenge]
    var completed: Int { tasks.filter(\.done).count }
    init(monday: String, start: String, days: [TravelDay]) {
        self.monday = monday
        let available = TravelCalendar.monday(start) == monday ? 7 - TravelCalendar.offset(start) : 7
        let rows = days.filter { $0.week == monday && $0.day >= start }
        tasks = [
            .init(
                id: "出门走走", symbol: "figure.walk", count: rows.filter(\.active).count, target: min(4, available)),
            .init(id: "完成步数目标", symbol: "target", count: rows.filter(\.reached).count, target: min(2, available)),
            .init(
                id: "沿线路前进", symbol: "point.topleft.down.to.point.bottomright.curvepath",
                count: rows.filter(\.traveled).count, target: min(3, available)),
        ]
    }
}

enum Friendship {
    static let levels = [0, 30, 100, 300, 600]
    static let titles = ["初次见面", "熟悉的朋友", "默契旅伴", "最佳拍档", "一生的旅伴"]
    static func level(_ points: Int) -> Int { levels.lastIndex(where: { $0 <= points }) ?? 0 }
}

enum MorningPlan: String, CaseIterable, Identifiable {
    case easy = "轻松"
    case usual = "日常"
    case extra = "挑战"
    var id: String { rawValue }
    func goal(_ standard: Int) -> Int {
        let ratio = self == .easy ? 0.7 : (self == .usual ? 1 : 1.3)
        return min(100_000, max(1000, Int((Double(standard) * ratio).rounded())))
    }
}
