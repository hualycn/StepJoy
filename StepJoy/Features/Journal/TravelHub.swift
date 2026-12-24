import SwiftData
import SwiftUI

struct TravelHub: View {
    let entries: [TravelEntry]
    let contentWidth: CGFloat
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stories = entries.filter { $0.storyID != nil }
        let waiting = stories.contains { $0.choice == nil }
        let count = if contentWidth < 160 || typeSize >= .accessibility3 {
            1
        } else if contentWidth < 300 || typeSize >= .xxLarge {
            2
        } else {
            4
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: count), spacing: 12) {
            NavigationLink {
                WeeklyChallengeView()
            } label: {
                icon("周挑战", "trophy.fill", 0xc57122)
            }.accessibilityIdentifier("travel.week")
            NavigationLink {
                StoryListView()
            } label: {
                icon("沿途故事", "book.pages.fill", 0x327c70, waiting)
            }.accessibilityIdentifier("travel.story")
            NavigationLink {
                FootprintView()
            } label: {
                icon("足迹地图", "map.fill", 0x367ba2)
            }.accessibilityIdentifier("travel.map")
            NavigationLink {
                TravelReportView()
            } label: {
                icon("旅行报告", "chart.bar.fill", 0x99639b)
            }.accessibilityIdentifier("travel.report")
        }.buttonStyle(.plain).padding(.vertical, 12).background(
            Color.themeCard, in: RoundedRectangle(cornerRadius: 16))
    }

    private func icon(_ name: String, _ symbol: String, _ rgb: UInt, _ dot: Bool = false) -> some View {
        VStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 19)).foregroundStyle(Color(hex: rgb))
                .frame(width: 40, height: 40).background(Color(hex: rgb).opacity(0.12), in: Circle())
                .overlay(alignment: .topTrailing) { if dot { Circle().fill(.red).frame(width: 9, height: 9) } }
            Text(name).font(.themeFootnote).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
    }
}

private struct WeeklyChallengeView: View {
    @Query private var days: [TravelDay]
    @Query private var profiles: [TravelProfile]
    @Environment(\.currentArtForecast) private var forecast
    @State private var selection: String?
    var body: some View {
        let start = profiles.first.map { TravelEntry.dayString($0.since) } ?? forecast.day
        let thisWeek = TravelCalendar.monday(forecast.day)
        let options = Set(days.map(\.week) + [thisWeek]).sorted(by: >)
        let week = TravelWeek(monday: selection ?? thisWeek, start: start, days: days)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Menu {
                    ForEach(options, id: \.self) { monday in
                        Button(monday == thisWeek ? "本周" : monday + " 起") {
                            selection = monday == thisWeek ? nil : monday
                        }
                    }
                } label: {
                    Label(
                        week.monday + " 起 · " + (week.monday == thisWeek ? "本周" : "历史挑战"), systemImage: "calendar")
                }
                HStack(spacing: 16) {
                    Image(systemName: week.completed == 3 ? "star.circle.fill" : "trophy.fill")
                        .font(.largeTitle).foregroundStyle(week.completed >= 2 ? Color.orange : .secondary)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("已完成 \(week.completed) / 3 项").font(.themePageTitle)
                        Text(["任选两项，赢取本周印章", "再完成一项就能盖章", "已获周章，再完成一项点亮金星", "金星周章已点亮"][week.completed])
                            .font(.themeFootnote)
                    }
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading).background(
                    Color.themeCardWarm, in: RoundedRectangle(cornerRadius: 16))
                ForEach(week.tasks) { task in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label(task.id, systemImage: task.symbol).font(.themeSectionTitle)
                            Spacer()
                            Text("\(task.count) / \(task.target) 天").font(.themeFootnote)
                            if task.done {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.themeLeadGreen)
                            }
                        }
                        ProgressView(value: min(Double(task.count) / Double(task.target), 1)).tint(
                            Color.themeAccentFill)
                    }.padding().background(Color.themeCard, in: RoundedRectangle(cornerRadius: 16))
                }
                Text("每周一开始。当天有步数或距离就算出门，选中的线路有新增里程就算前进。首次使用按本周剩余天数调整要求，休息不会清空进度。")
                    .font(.themeFootnote).foregroundStyle(.secondary)
            }.padding()
        }.inVisiblePane().background(Color.themeBackground).navigationTitle("每周挑战")
            .navigationBarTitleDisplayMode(.inline)
    }
}

private struct StoryListView: View {
    @Query(sort: \TravelEntry.day, order: .reverse) private var entries: [TravelEntry]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let cards = entries.filter { $0.storyID != nil }
        let stack = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
        ScrollView {
            if cards.isEmpty {
                ContentUnavailableView(
                    "在旅途中遇见故事", systemImage: "book.pages", description: Text("收到第一张明信片时，故事就会开始。"))
            }
            LazyVStack(spacing: 14) {
                ForEach(cards, id: \.key) { card in
                    if let story = RoadStory.find(card.storyID) {
                        NavigationLink {
                            StoryDetail(card: card, story: story)
                        } label: {
                            stack {
                                TravelImage(request: .init(art: card.art, thumbnail: true, collected: true))
                                    .frame(maxWidth: typeSize.isAccessibilitySize ? 240 : 105)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(story.scene).font(.themeSectionTitle)
                                    Text(card.place).font(.themeBody)
                                    Text(card.day).font(.themeCaption).foregroundStyle(.secondary)
                                    if card.choice == nil {
                                        Text("等你选择").font(.themeFootnote).foregroundStyle(Color.themeAccentText)
                                    }
                                }.multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                if !typeSize.isAccessibilitySize {
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                }
                            }.padding().background(Color.themeCard, in: RoundedRectangle(cornerRadius: 16))
                        }.buttonStyle(.plain).accessibilityIdentifier("story." + card.key)
                    }
                }
            }.padding()
        }.inVisiblePane().background(Color.themeBackground).navigationTitle("沿途故事")
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct StoryDetail: View {
    let card: TravelEntry
    let story: RoadStory
    @Environment(\.modelContext) private var context
    @State private var failed = false
    var body: some View {
        AdaptivePage(spacing: 18) {
            TravelImage(request: .init(art: card.art.landscape)).clipShape(RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 18) {
                Text(card.place + " · " + card.day).font(.themeFootnote).foregroundStyle(.secondary)
                Text(story.scene).font(.themePageTitle)
                Text(story.prompt).lineSpacing(6)
                if let choice = card.choice, story.endings.indices.contains(choice) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label(story.choices[choice], systemImage: "bookmark.fill").foregroundStyle(
                            Color.themeAccentText)
                        Text(story.endings[choice]).lineSpacing(6)
                    }.padding().frame(maxWidth: .infinity, alignment: .leading).background(
                        Color.themeCardWarm, in: RoundedRectangle(cornerRadius: 16))
                } else {
                    ForEach(story.choices.indices, id: \.self) { index in
                        Button {
                            do { try card.chooseStory(index, context: context) } catch { failed = true }
                        } label: {
                            Text(story.choices[index]).frame(maxWidth: .infinity).padding(.vertical, 6)
                        }.buttonStyle(.bordered).accessibilityIdentifier("story.choice.\(index)")
                    }
                    Text("选择会留在手账里，不影响线路进度。").font(.themeFootnote).foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).pageColumn(.secondary)
        }.background(Color.themeBackground).navigationTitle("沿途故事")
            .navigationBarTitleDisplayMode(.inline)
            .alert("未能保存选择，请重试", isPresented: $failed) { Button("好", role: .cancel) {} }
    }
}

extension TravelEntry {
    func chooseStory(_ index: Int, context: ModelContext) throws {
        guard choice == nil, let story = RoadStory.find(storyID), story.choices.indices.contains(index) else {
            return
        }
        choice = index
        do { try context.save() } catch {
            choice = nil
            context.rollback()
            throw error
        }
    }
}
