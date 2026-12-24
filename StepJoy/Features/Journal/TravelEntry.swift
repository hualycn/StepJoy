import CryptoKit
import Foundation
import SwiftData

// 与线路分开保存。清零进度、换线或替换内置内容均不会级联删除收藏。
@Model
final class TravelEntry {
    @Attribute(.unique) var key: String
    var kind: String
    var place: String
    var route: String
    var day: String
    var phase: String
    var date: Date?
    var version = 1
    var favorite = false
    var postmarked = false
    var gold = false
    var storyID: String?
    var choice: Int?
    var storyChecked = false
    var goal: Int

    init(
        key: String, kind: TravelArtwork.Kind, place: String, route: String, date: Date?, goal: Int = 0
    ) {
        self.key = key
        self.kind = kind.rawValue
        self.place = place
        self.route = route
        // 保留旅行日与画面时段，原始运动开始时刻只用于这一轮结算。
        self.date = date.map { Calendar.current.startOfDay(for: $0) }
        day = date.map { Self.dayString($0) } ?? ""
        phase =
            kind == .postcard
            ? Daylight(hour: Calendar.current.component(.hour, from: date ?? .now)).rawValue
            : Daylight.daytime.rawValue
        self.goal = goal
    }

    nonisolated static func dayString(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d.%02d.%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    var art: TravelArtwork {
        let type = TravelArtwork.Kind(rawValue: kind) ?? .stamp
        return TravelArtwork(
            kind: type, place: place, light: Daylight(rawValue: phase) ?? .daytime,
            subtitle: isAward ? key : (type == .postcard ? day : (type == .finish ? route : "")), version: version)
    }

    var isAward: Bool { kind == "honor" || kind == "mileage" }
    var title: String { kind == TravelArtwork.Kind.finish.rawValue ? route : place }
}

@Model
final class JournalStart {
    var date: Date
    init(date: Date) { self.date = date }
}

// 一个选线时段在同一 UTC 日、同一本地日期中已分配的里程。重置不会删除历史手账。
@Model
final class JournalDistance {
    @Attribute(.unique) var key: String
    var day: String
    var route: String
    var meters: Double
    var paired = false

    init(key: String, day: String, route: String) {
        self.key = key
        self.day = day
        self.route = route
        meters = 0
    }
}

@MainActor
struct TravelJournal {
    let context: ModelContext
    private var inserted = Set<String>()

    init(context: ModelContext) { self.context = context }

    // 只在首次启用时依据已确认的进度补章，不猜测曾经抵达的日期。
    mutating func prepare(at date: Date) throws {
        guard try context.fetchCount(FetchDescriptor<JournalStart>()) == 0 else { return }
        do {
            for progress in try context.fetch(FetchDescriptor<RouteProgress>())
            where progress.totalDistance > 0 {
                try award(route: progress.route, from: 0, to: progress.totalDistance, dates: [], goal: 0)
            }
            context.insert(JournalStart(date: date))
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private mutating func put(_ key: String, _ entry: @autoclosure () -> TravelEntry) throws {
        guard inserted.insert(key).inserted else { return }
        let query = FetchDescriptor<TravelEntry>(predicate: #Predicate { $0.key == key })
        if try context.fetchCount(query) == 0 { context.insert(entry()) }
    }

    mutating func record(
        _ bucket: HealthUpdate.Bucket, route: Route, from previous: Double,
        increase: Double, since start: Date, state: AppState,
        add: (JournalDistance, Double, Date) -> Void
    ) throws {
        var parts: [(Date, JournalDistance, Double, Date)] = []
        for window in bucket.windows where window.firstMovement >= start {
            let day = TravelEntry.dayString(window.firstMovement)
            let identity = [
                route.id.uuidString, String(bucket.period.start.timeIntervalSinceReferenceDate),
                String(bucket.day.timeIntervalSinceReferenceDate), day,
            ].joined(separator: "|")
            let key = Data(SHA256.hash(data: Data(identity.utf8))).base64EncodedString()
            let descriptor = FetchDescriptor<JournalDistance>(predicate: #Predicate { $0.key == key })
            let record =
                try context.fetch(descriptor).first ?? JournalDistance(key: key, day: day, route: route.name)
            let amount = window.distance.map { max(0, $0 - record.meters) } ?? increase
            if amount > 0 {
                parts.append((window.firstMovement, record, amount, window.lastMovement ?? window.firstMovement))
            }
        }
        var position = previous
        let measured = parts.reduce(0) { $0 + $1.2 }
        let available = min(measured, increase)
        for (date, record, amount, last) in parts {
            let share = available * (amount / measured)
            if record.modelContext == nil { context.insert(record) }
            add(record, share, last)
            try award(
                route: route, from: position, to: position + share, dates: [date],
                goal: state.effectiveGoal(on: date))
            position += share
        }
        if position < previous + increase {
            try award(route: route, from: position, to: previous + increase, dates: [], goal: 0)
        }
    }

    // 在进度事务内只登记收藏，图片由提交后的观察者处理。
    mutating func award(
        route: Route, from previous: Double, to distance: Double, dates: [Date], goal: Int
    ) throws {
        guard distance > previous else { return }
        let stops = route.segments.sorted { $0.order < $1.order }
        guard let place = stops.last(where: { $0.distanceFromStart <= distance })?.node.name else {
            return
        }
        for segment in stops
        where segment.distanceFromStart > previous && segment.distanceFromStart <= distance {
            let name = segment.node.name
            let key = "place." + TravelPlace.named(name).id
            try put(
                key, TravelEntry(key: key, kind: .stamp, place: name, route: route.name, date: dates.last))
        }
        if previous < route.totalDistance && distance >= route.totalDistance {
            let key = "finish." + route.id.uuidString
            try put(
                key, TravelEntry(key: key, kind: .finish, place: place, route: route.name, date: dates.last)
            )
        }
        for date in dates {
            let key = "day." + TravelEntry.dayString(date)
            try put(
                key,
                TravelEntry(
                    key: key, kind: .postcard, place: place, route: route.name, date: date, goal: goal))
        }
    }

}
