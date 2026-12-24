import Foundation
import SwiftData

/// 只读已确认的行程，奖励写入失败时可在下次同步按相同键重新结算。
@MainActor
struct TravelLife {
    let context: ModelContext

    func prepare(state: AppState, at now: Date = .now) throws {
        guard try context.fetchCount(FetchDescriptor<TravelProfile>()) == 0 else { return }
        let baseline = try context.fetch(FetchDescriptor<RouteProgress>()).reduce(0) { $0 + $1.totalDistance }
        context.insert(TravelProfile(since: now, baseline: baseline))
        if state.currentCompanion != nil && state.firstCompanionAt == nil { state.firstCompanionAt = now }
        do { try context.save() } catch {
            context.rollback()
            throw error
        }
    }

    static func milestones(after baseline: Double, through meters: Double) -> [Int] {
        guard meters.isFinite, meters >= 1000, meters > baseline else { return [] }
        let fixed = [1, 10, 50, 100, 500, 1000, 2000, 5000]
        let minimum = max(6000, (Int(baseline / 1_000_000) + 1) * 1000)
        return fixed.filter { Double($0) * 1000 > baseline && Double($0) * 1000 <= meters }
            + Array(stride(from: minimum, through: Int(meters / 1000), by: 1000))
    }

    func settle(
        state: AppState, snapshots: [DailyStepRecord] = [], refreshed: [DailyStepRecord] = [],
        interaction: Bool = false,
        now: Date = .now
    ) throws {
        do {
            guard let profile = try context.fetch(FetchDescriptor<TravelProfile>()).first else { return }
            let since = TravelEntry.dayString(profile.since)
            let today = TravelEntry.dayString(now)
            let companion = state.currentCompanion
            var days = Dictionary(
                uniqueKeysWithValues: try context.fetch(FetchDescriptor<TravelDay>()).map { ($0.day, $0) })
            func row(_ day: String, fallback: Int? = nil) -> TravelDay {
                if let known = days[day] { return known }
                let item = TravelDay(day: day, goal: fallback ?? state.dailyStepGoal)
                context.insert(item)
                days[day] = item
                return item
            }
            let current = row(today)
            let todayGoal = state.effectiveGoal(on: now)
            if current.goal != todayGoal { current.goal = todayGoal }
            if interaction, companion != nil { current.interacted = true }
            let entries = try context.fetch(FetchDescriptor<TravelEntry>(sortBy: [SortDescriptor(\.day)]))
            let cards = entries.filter { $0.kind == "postcard" }
            for card in cards where card.day >= since {
                let day = row(card.day, fallback: card.goal)
                if !day.traveled { day.traveled = true }
                if !day.active { day.active = true }
                if card.goal != day.goal { card.goal = day.goal }
                if card.postmarked && !day.reached { day.reached = true }
            }
            let paired = FetchDescriptor<JournalDistance>(predicate: #Predicate { $0.paired && $0.day >= since })
            for contribution in try context.fetch(paired) where contribution.meters > 0 {
                let item = row(contribution.day)
                if !item.paired { item.paired = true }
            }
            for sample in snapshots + refreshed where sample.hasData {
                let day = TravelEntry.dayString(sample.date)
                guard day >= since && day <= today else { continue }
                let item = row(day)
                if item.steps != sample.steps { item.steps = sample.steps }
                if !item.active && (sample.steps > 0 || sample.distance > 0) { item.active = true }
            }
            for sample in refreshed where sample.hasData {
                days[TravelEntry.dayString(sample.date)]?.needsActivity = false
            }
            for day in days.values where !day.reached && (day.steps ?? 0) >= day.goal { day.reached = true }
            for card in cards where days[card.day]?.reached == true && !card.postmarked {
                card.postmarked = true
            }

            var awards = Dictionary(uniqueKeysWithValues: entries.map { ($0.key, $0) })
            @discardableResult
            func unlock(
                _ key: String, _ title: String, _ reason: String, at date: Date? = nil,
                kind: TravelArtwork.Kind = .honor
            ) -> TravelEntry {
                if let existing = awards[key] { return existing }
                let stamp = TravelEntry(key: key, kind: kind, place: title, route: reason, date: date ?? now)
                context.insert(stamp)
                awards[key] = stamp
                return stamp
            }
            if let first = cards.first {
                unlock("special.first", "第一封风景", "收到第一张旅行明信片", at: first.date)
            }
            let overtake = OvertakeType.userOvertakes.rawValue
            var request = FetchDescriptor<OvertakeEvent>(
                predicate: #Predicate { $0.typeRaw == overtake },
                sortBy: [SortDescriptor(\.date)])
            request.fetchLimit = 1
            if let first = try context.fetch(request).first {
                unlock("special.lead", "迎风超越", "第一次在旅途中超过伙伴", at: first.date)
            }
            for km in Self.milestones(after: profile.baseline, through: profile.meters) {
                unlock("mileage.\(km)", "\(km) 公里", "累计旅行里程达到 \(km) 公里", kind: .mileage)
            }
            let weeks = Dictionary(grouping: days.values, by: \.week)
            for (monday, rows) in weeks {
                let week = TravelWeek(monday: monday, start: since, days: rows)
                guard week.completed >= 2 else { continue }
                let key = "week." + monday
                if awards[key] == nil, companion != nil, let last = rows.max(by: { $0.day < $1.day }),
                    let joined = state.firstCompanionAt, TravelEntry.dayString(joined) <= last.day
                {
                    last.weeklyBonus = true
                }
                let badge = unlock(key, "每周挑战", "\(monday) 起的一周，完成至少两项挑战")
                if week.completed == 3 && !badge.gold { badge.gold = true }
            }
            let previous = Friendship.level(profile.points)
            let points = days.values.reduce(0) { $0 + $1.points }
            let pairedDays = days.values.filter(\.paired).count
            if profile.points != points { profile.points = points }
            if profile.pairedDays != pairedDays { profile.pairedDays = pairedDays }
            for count in [7, 30, 100, 365] where count <= profile.pairedDays {
                unlock("special.pair.\(count)", "同行 \(count) 天", "和伙伴一起前进了 \(count) 天")
            }
            let level = Friendship.level(profile.points)
            if level == Friendship.levels.count - 1 {
                unlock("special.friend", "一生的旅伴", "与伙伴达到最高亲密等级")
            }
            var hasStory = cards.contains { $0.storyID != nil }
            var recent = cards.compactMap(\.storyID)
            for card in cards where !card.storyChecked {
                card.storyChecked = true
                if !hasStory || Int.random(in: 0..<100) < 35 {
                    let tale = RoadStory.pick(for: card.place, avoiding: Set(recent.suffix(3)))
                    card.storyID = tale.id
                    recent.append(tale.id)
                    hasStory = true
                }
            }
            if let companion {
                try deliver(
                    companion, cards: cards, now: now, previous: previous, level: level, paired: current.paired)
            }
            if context.hasChanges { try context.save() }
        } catch {
            context.rollback()
            throw error
        }
    }

    private func deliver(
        _ companion: Companion, cards: [TravelEntry], now: Date, previous: Int, level: Int, paired: Bool
    ) throws {
        let type = companion.typeRaw
        // 当天的同行信和升级信归首次发信的伙伴，换形象后仍保留原信与已读状态。
        func sent(_ key: String) throws -> Bool {
            try context.fetchCount(FetchDescriptor<TravelLetter>(predicate: #Predicate { $0.key == key })) > 0
        }
        func send(_ key: String, _ title: String, _ body: String) {
            context.insert(TravelLetter(key: key, companion: companion, date: now, title: title, message: body))
        }
        let lively = companion.personality == .energetic
        let welcome = "welcome." + type
        if try !sent(welcome) {
            send(
                welcome, "一起出发吧",
                lively
                    ? "我把鞋带系好了！路上要是遇到有趣的事，记得停下来叫我一声。\n\n想见我的时候，点点我的脑袋就好。"
                    : "我挑了一条安静的小路，想和你一起走走。\n\n走得慢一点也没关系。累了就停一停，我会在这里等你。")
        }
        if level > previous {
            let notes = [
                "", "我已经认得你的脚步声了。下次见面，记得和我打个招呼！",
                "今天收到一条暖和的围巾。我们走过的路，像围巾上的针脚，一点点连在了一起。",
                "我准备好帽子和背包了。接下来，无论是翻过山口还是绕湖散步，都带上我吧。",
                "我还记得我们第一次出发的样子。能陪你走到这里，真好。下一段路也一起走吧。",
            ]
            for index in (previous + 1)...level where try !sent("level.\(index)") {
                send("level.\(index)", Friendship.titles[index], notes[index])
            }
        }
        guard paired, let card = cards.last, card.day == TravelEntry.dayString(now)
        else { return }
        let journeyKey = "journey." + card.day
        guard try !sent(journeyKey) else { return }
        let place = TravelPlace.named(card.place)
        let detail = RoadStory.find(card.storyID)?.scene ?? (place.features.first ?? "沿途的景色")
        let count = try context.fetchCount(FetchDescriptor<TravelLetter>(
            predicate: #Predicate { $0.sender == type && $0.key.starts(with: "journey.") }))
        let opening = [
            "今天的明信片上，我最喜欢的是\(detail)。",
            "我在手账上留了一个小记号，提醒自己别忘了\(detail)。",
            "要是能把今天装进口袋，我一定会带上\(detail)。",
            "闭上眼睛，我好像还能看见\(place.name)的样子。你也记得\(detail)吗？",
            "今天路上有好多值得画下来的东西。我先挑了\(detail)。",
        ]
        let endings =
            lively
            ? [
                "明天我来带路，你负责挑下一处风景！", "走得真痛快，隔空击个掌吧！",
                "想不想猜猜，下一次会遇见什么？", "刚才我偷偷练了练脚力，下次可要追上你！",
            ]
            : [
                "等你有空，我们再翻开这张明信片。", "慢慢走的日子，也有许多小惊喜。",
                "收好今天的风景，今晚好好休息。", "谢谢你陪我走过今天这一程。",
            ]
        let goalLine = card.postmarked ? "今天还一起完成了步数目标。" : ""
        let body = opening[count % opening.count] + goalLine + "\n\n" + endings[count % endings.count]
        send(journeyKey, "写在\(place.name)", "\(card.day) · \(card.route)\n\n\(body)")
    }
}
