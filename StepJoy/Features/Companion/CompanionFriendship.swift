import SwiftData
import SwiftUI

enum CompanionOutfit: String, CaseIterable {
    case plain, flower, bow, scarf, hat, pack, crown
    var title: String {
        switch self {
        case .plain: "轻装"
        case .flower: "小雏菊"
        case .bow: "蝴蝶结"
        case .scarf: "暖围巾"
        case .hat: "远行帽"
        case .pack: "旅行包"
        case .crown: "星光冠"
        }
    }
    var cost: Int {
        switch self {
        case .plain, .flower: 0
        case .bow: 30
        case .scarf: 100
        case .hat, .pack: 300
        case .crown: 600
        }
    }
}

struct DressedCompanion: View {
    let companion: Companion
    let size: CGFloat
    var preview: CompanionOutfit? = nil
    var body: some View {
        let outfit = preview ?? CompanionOutfit(rawValue: companion.outfit) ?? .plain
        ZStack {
            if outfit == .pack {
                Image(systemName: "backpack.fill").symbolRenderingMode(.palette)
                    .foregroundStyle(Color.orange, Color.brown).font(.system(size: size * 0.43))
                    .offset(x: size * 0.23, y: size * 0.14)
            }
            Text(companion.type.emoji).font(.system(size: size * 0.55))
            switch outfit {
            case .flower:
                Text("🌼").font(.system(size: size * 0.21)).offset(x: size * 0.18, y: -size * 0.19)
            case .bow:
                Text("🎀").font(.system(size: size * 0.24)).offset(y: size * 0.25)
            case .scarf:
                ZStack {
                    Capsule().fill(.red).frame(width: size * 0.1, height: size * 0.22).rotationEffect(
                        .degrees(-24)
                    )
                    .offset(x: size * 0.13, y: size * 0.06)
                    Capsule().fill(.red.gradient).frame(width: size * 0.5, height: size * 0.1)
                    Capsule().fill(.yellow.opacity(0.85)).frame(width: size * 0.45, height: size * 0.018)
                }.offset(y: size * 0.22)
            case .hat:
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.07).fill(Color.brown.gradient)
                        .frame(width: size * 0.34, height: size * 0.18)
                    Capsule().fill(.orange).frame(width: size * 0.35, height: size * 0.04).offset(y: size * 0.05)
                    Ellipse().fill(.brown).frame(width: size * 0.57, height: size * 0.06).offset(y: size * 0.085)
                }.rotationEffect(.degrees(-10)).offset(y: -size * 0.26)
            case .crown:
                Image(systemName: "crown.fill").font(.system(size: size * 0.25)).foregroundStyle(.yellow.gradient)
                    .shadow(color: .brown.opacity(0.4), radius: 1).offset(y: -size * 0.28)
            default: EmptyView()
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct FriendshipPanel: View {
    let companion: Companion
    @Binding var response: String
    @Query private var profiles: [TravelProfile]
    @Query private var letters: [TravelLetter]
    @Query private var states: [AppState]
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let points = profiles.first?.points ?? 0
        let level = Friendship.level(points)
        let next = Friendship.levels.dropFirst(level + 1).first
        let unread = letters.filter { !$0.opened && $0.sender == companion.typeRaw }.count
        let row = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        VStack(alignment: .leading, spacing: 10) {
            row {
                Text("Lv.\(level+1)  \(Friendship.titles[level])").font(.themeSectionTitle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("亲密度 \(points)" + (next.map { " / \($0)" } ?? "")).font(.themeFootnote)
            }
            ProgressView(value: Double(points), total: Double(next ?? max(1, points))).tint(Color.themeAccentFill)
            if !response.isEmpty {
                Text(response).font(.themeFootnote).foregroundStyle(Color.themeAccentText)
            }
            row {
                Button {
                    interact("打招呼")
                } label: {
                    Label("打招呼", systemImage: "hand.wave.fill")
                }.accessibilityIdentifier("friend.hello")
                    .frame(maxWidth: .infinity, alignment: .leading)
                NavigationLink {
                    WardrobeView(companion: companion)
                } label: {
                    Label("换装", systemImage: "tshirt.fill")
                }.frame(maxWidth: .infinity, alignment: .leading)
                NavigationLink {
                    MailboxView(companion: companion)
                } label: {
                    Label(
                        unread == 0 ? "来信" : "来信 \(unread)",
                        systemImage: unread == 0 ? "envelope" : "envelope.badge.fill")
                }.accessibilityIdentifier("friend.mail")
            }.font(.themeFootnote.weight(.medium)).buttonStyle(.borderless)
        }
    }

    private func interact(_ action: String) {
        guard let state = states.first else { return }
        response = FriendshipAction.perform(action, state: state, context: context)
    }
}

enum FriendshipAction {
    static func perform(_ action: String, state: AppState, context: ModelContext) -> String {
        guard let partner = state.currentCompanion else { return "" }
        do {
            let day = TravelEntry.dayString(.now)
            let request = FetchDescriptor<TravelDay>(predicate: #Predicate { $0.day == day && $0.interacted })
            let first = try context.fetchCount(request) == 0
            if first { try TravelLife(context: context).settle(state: state, interaction: true) }
            let suffix = first ? " · 亲密度 +1" : ""
            let lines =
                action == "摸摸头"
                ? ["再摸一下，好不好？", "嗯，好舒服呀。", "今天也喜欢和你在一起！"]
                : (partner.personality == .gentle ? ["你好呀，今天慢慢走。", "见到你真好。"] : ["嗨，出发吧！", "击个掌，一起走！"])
            return (lines.randomElement() ?? "你好呀！") + suffix
        } catch { return "未能记录互动，请再试一次。" }
    }
}

struct PetAvatar: View {
    let companion: Companion
    let mood: CompanionMood
    @Binding var response: String
    @Query private var states: [AppState]
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var taps = 0
    var body: some View {
        Button {
            if let state = states.first {
                response = FriendshipAction.perform("摸摸头", state: state, context: context)
                taps += 1
            }
        } label: {
            VStack(spacing: 0) {
                CompanionAnimationView(companion: companion, mood: mood, size: 84)
                    .overlay(alignment: .topTrailing) {
                        if taps > 0 {
                            Image(systemName: "heart.fill").foregroundStyle(.pink)
                                .symbolEffect(.bounce, value: reduce ? 0 : taps)
                        }
                    }
                Text("摸摸头").font(.themeCaption).foregroundStyle(Color.themeAccentText)
            }
        }.buttonStyle(.plain).accessibilityLabel("摸摸头").accessibilityIdentifier("friend.pet")
    }
}

private struct WardrobeView: View {
    let companion: Companion
    @Query private var profiles: [TravelProfile]
    @Environment(\.modelContext) private var context
    @State private var error = false
    var body: some View {
        let points = profiles.first?.points ?? 0
        List {
            Section {
                HStack {
                    CompanionAnimationView(companion: companion, size: 96)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(companion.name).font(.themePageTitle)
                        Text("亲密度 \(points) · 同行 \(profiles.first?.pairedDays ?? 0) 天")
                            .foregroundStyle(.secondary).font(.themeFootnote)
                    }
                }
            } footer: {
                Text("阿步与团团共享等级，分别保留穿搭。每天首次互动 +1，同行前进 +5，同行日步数达标再 +3，完成每周挑战 +10。")
            }
            Section("选择装扮") {
                ForEach(CompanionOutfit.allCases, id: \.rawValue) { item in
                    Button {
                        guard points >= item.cost else { return }
                        companion.outfit = item.rawValue
                        do { try context.save() } catch {
                            context.rollback()
                            self.error = true
                        }
                    } label: {
                        HStack {
                            DressedCompanion(companion: companion, size: 58, preview: item)
                            Text(item.title).foregroundStyle(.primary)
                            Spacer()
                            if points < item.cost {
                                Label("\(item.cost) 点解锁", systemImage: "lock.fill").font(.themeFootnote)
                            } else if companion.outfit == item.rawValue {
                                Image(systemName: "checkmark.circle.fill").accessibilityLabel("穿戴中")
                            }
                        }
                    }.disabled(points < item.cost).accessibilityIdentifier("outfit." + item.rawValue)
                }
            }
        }.inVisiblePane().navigationTitle("伙伴换装")
            .alert("保存失败，请再试一次", isPresented: $error) { Button("好", role: .cancel) {} }
    }
}

private struct MailboxView: View {
    let companion: Companion
    @Query(sort: \TravelLetter.date, order: .reverse) private var letters: [TravelLetter]
    var body: some View {
        let mail = letters.filter { $0.sender == companion.typeRaw }
        List(mail, id: \.key) { letter in
            NavigationLink {
                LetterDetail(letter: letter)
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: letter.opened ? "envelope.open" : "envelope.badge.fill")
                        .foregroundStyle(Color.themeAccentText)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(letter.title).font(.themeSectionTitle)
                        Text(TravelEntry.dayString(letter.date)).font(.themeFootnote).foregroundStyle(.secondary)
                    }
                }
            }
        }.overlay { if mail.isEmpty { ContentUnavailableView("暂时没有来信", systemImage: "envelope") } }
            .inVisiblePane()
            .navigationTitle(companion.name + "的来信")
    }
}

private struct LetterDetail: View {
    let letter: TravelLetter
    @Environment(\.modelContext) private var context
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Label(TravelEntry.dayString(letter.date), systemImage: "envelope.open").foregroundStyle(
                    Color.themeAccentText)
                Text(letter.title).font(.themePageTitle)
                Text(letter.message).lineSpacing(8)
                Text("—— " + letter.name).frame(maxWidth: .infinity, alignment: .trailing)
            }.padding(24).background(Color.themeCard, in: RoundedRectangle(cornerRadius: 20)).padding()
        }.inVisiblePane().background(Color.themeBackground).navigationTitle("伙伴来信").onAppear {
            if !letter.opened {
                letter.opened = true
                context.saveAndLog()
            }
        }
    }
}
