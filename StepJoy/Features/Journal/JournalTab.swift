import SwiftData
import SwiftUI

struct JourneyLandscape: View {
    @Environment(\.currentArtForecast) private var forecast

    var body: some View {
        if let place = forecast.places.first {
            NavigationLink {
                LandscapeDetail(place: place, light: forecast.light)
            } label: {
                TravelImage(
                    request: .init(art: .init(kind: .landscape, place: place, light: forecast.light))
                )
                .overlay(alignment: .bottomLeading) {
                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("沿途风景 · " + forecast.light.title).font(.themeFootnote)
                            Text(place).font(.themePageTitle).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.left.and.arrow.down.right").padding(10).background(
                            .black.opacity(0.28), in: Circle())
                    }
                    .padding(16)
                    .foregroundStyle(.white)
                    .background(
                        LinearGradient(
                            colors: [.clear, .black.opacity(0.67)], startPoint: .top, endPoint: .bottom))
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
            }.buttonStyle(.plain)
                .accessibilityLabel("查看沿途风景，" + place)
        }
    }
}

private struct LandscapeDetail: View {
    let place: String
    @State var light: Daylight
    var body: some View {
        AdaptivePage(spacing: 18, bottomPadding: 20) {
            TravelImage(request: .init(art: .init(kind: .landscape, place: place, light: light)))
                .overlay { LandscapeMotion(place: place, light: light) }
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
            LandscapeTimeControls(light: $light).pageColumn(.secondary)
        }.background(Color.themeBackground).navigationTitle(place).navigationBarTitleDisplayMode(
            .inline)
    }
}

private struct LandscapeTimeControls: View {
    @Binding var light: Daylight
    @Environment(\.pageMetrics) private var pageMetrics
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if typeSize.isAccessibilitySize || pageMetrics.contentWidth < 280 {
                picker.pickerStyle(.menu)
            } else {
                picker.pickerStyle(.segmented)
            }
            Text("切换时段，看看同一站的四种光景。这里展示的是本地绘制的旅行插画。")
                .font(.themeBody).foregroundStyle(.secondary)
        }
    }

    private var picker: some View {
        Picker("时段", selection: $light) {
            ForEach(Daylight.allCases, id: \.self) { period in Text(period.title).tag(period) }
        }
    }
}

struct JournalTab: View {
    let onSelectRoute: () -> Void
    @Query(sort: [
        SortDescriptor(\TravelEntry.date, order: .reverse),
        SortDescriptor(\TravelEntry.key, order: .reverse),
    ]) private var entries: [TravelEntry]
    @Environment(\.currentArtForecast) private var forecast
    @Environment(ArtworkQueue.self) private var queue
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var section = 0
    @State private var awardsOnly = false

    var body: some View {
        let list = entries.filter { item in
            switch section {
            case 0: return item.kind == TravelArtwork.Kind.postcard.rawValue
            case 1: return item.kind != TravelArtwork.Kind.postcard.rawValue && (!awardsOnly || item.isAward)
            default: return item.favorite
            }
        }
        let featured = section == 0 ? list.first : nil
        let remaining = Array(list.dropFirst(featured == nil ? 0 : 1))
        NavigationStack {
            GeometryReader { geometry in
                let width = max(0, geometry.size.width - 32)
                ScrollView {
                    journalContent(featured: featured, remaining: remaining, width: width)
                        .padding(16)
                }
            }
            .inVisiblePane()
            .navigationTitle("旅行手账")
            .navigationBarTitleDisplayMode(.inline)
            .background(Color.themeBackground)
        }
    }

    private func journalContent(featured: TravelEntry?, remaining: [TravelEntry], width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            TravelHub(entries: entries, contentWidth: width)
            if typeSize.isAccessibilitySize || width < 280 {
                sectionPicker.pickerStyle(.menu)
            } else {
                sectionPicker.pickerStyle(.segmented)
            }
            if section == 1 && entries.contains(where: \.isAward) {
                Toggle("只看成就章与里程章", isOn: $awardsOnly).font(.themeBody).tint(Color.themeAccentFill)
            }
            if featured == nil && remaining.isEmpty {
                if section == 0 { JourneyLandscape() }
                empty
            }
            if let featured {
                latestCard(featured, width: width)
                latestStamps(width: width)
                if !remaining.isEmpty { Text("往期明信片").font(.themeSectionTitle) }
            }
            if !remaining.isEmpty {
                entryGrid(remaining, width: width)
            }
        }
    }

    private var sectionPicker: some View {
        Picker("内容", selection: $section) {
            Text("明信片").tag(0)
            Text("旅行护照").tag(1)
            Text("收藏").tag(2)
        }
    }

    private func entryGrid(_ entries: [TravelEntry], width: CGFloat) -> some View {
        let count: Int
        if typeSize.isAccessibilitySize || width < 280 {
            count = 1
        } else if typeSize < .xxLarge && width >= 620 {
            count = 4
        } else {
            count = 2
        }
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: count)
        return LazyVGrid(columns: columns, spacing: 14) {
            ForEach(Array(entries.enumerated()), id: \.element.key) { index, item in
                NavigationLink {
                    JournalDetail(entry: item)
                } label: {
                    JournalTile(entry: item)
                }.buttonStyle(.plain)
                    .accessibilityIdentifier("journal." + item.key)
                    .onAppear {
                        guard index % 4 == 0 else { return }
                        let next = entries.dropFirst(index + 4).prefix(8).map {
                            ArtRequest(art: $0.art, thumbnail: !$0.art.isStamp, collected: true)
                        }
                        queue.preheat(next)
                    }
            }
        }
    }

    private func latestCard(_ card: TravelEntry, width: CGFloat) -> some View {
        let goal = card.postmarked ? "，步数达标" : ""
        let description = "查看明信片，\(card.title)，\(card.day)，\(card.route)\(goal)"
        let compact = typeSize.isAccessibilitySize || width < 280
        let headerLayout = compact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 6))
        return VStack(alignment: .leading, spacing: 12) {
            headerLayout {
                Text(card.day == forecast.day ? "今日明信片" : "最新明信片")
                    .font(.themeSectionTitle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let place = forecast.places.first {
                    NavigationLink {
                        LandscapeDetail(place: place, light: forecast.light)
                    } label: {
                        Label("沿途风景", systemImage: "mountain.2").font(.themeFootnote)
                    }
                }
            }
            NavigationLink {
                JournalDetail(entry: card)
            } label: {
                VStack(spacing: 0) {
                    TravelImage(request: .init(art: card.art, collected: true))
                    headerLayout {
                        if card.favorite { Image(systemName: "heart.fill").foregroundStyle(.red) }
                        Label(card.route, systemImage: "map")
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if card.postmarked {
                            Label("步数达标", systemImage: "checkmark.seal.fill").foregroundStyle(
                                Color.themeAccentText)
                        }
                        if !compact {
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                    }
                    .font(.themeFootnote).padding(14)
                }
                .background(Color.themeCard, in: RoundedRectangle(cornerRadius: 14))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(description)
            .accessibilityIdentifier("journal." + card.key)
        }
    }

    @ViewBuilder private func latestStamps(width: CGFloat) -> some View {
        let stamps = entries.filter { $0.kind != TravelArtwork.Kind.postcard.rawValue }
        if !stamps.isEmpty {
            let headerLayout = typeSize.isAccessibilitySize || width < 280
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(spacing: 6))
            VStack(alignment: .leading, spacing: 12) {
                headerLayout {
                    Text("最近获得的印章").font(.themeSectionTitle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("全部 \(stamps.count) 枚") {
                        awardsOnly = false
                        section = 1
                    }.font(.themeFootnote)
                }
                HStack(spacing: 12) {
                    ForEach(stamps.prefix(3), id: \.key) { stamp in
                        NavigationLink {
                            JournalDetail(entry: stamp)
                        } label: {
                            TravelImage(request: .init(art: stamp.art, collected: true))
                                .frame(maxWidth: 140)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("查看印章，" + stamp.title)
                    }
                }
            }.padding(.top, 4)
        }
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Image(systemName: ["envelope.open", "seal", "heart"][section]).font(.title).foregroundStyle(
                Color.themeAccentText)
            Text(["第一张明信片", "等你来盖章", "喜欢的风景留在这里"][section]).font(.themeSectionTitle)
            Text(
                [
                    "在线路上前进后，每天会收到一张明信片。达到步数目标，还会盖上邮戳。",
                    "抵达沿途地点会获得地点章，走完全程或章节会获得完赛章。",
                    "打开明信片或印章，轻点爱心即可收藏。",
                ][section]
            ).font(.themeBody)
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            if forecast.places.isEmpty && section != 2 {
                Button("选择线路", action: onSelectRoute).buttonStyle(.borderedProminent).tint(
                    Color.themeAccentFill)
            }
        }.frame(maxWidth: .infinity).padding(24)
            .background(Color.themeCard, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct JournalTile: View {
    let entry: TravelEntry
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TravelImage(request: .init(art: entry.art, thumbnail: !entry.art.isStamp, collected: true))
                .padding(entry.art.isStamp ? 10 : 0)
                .overlay(alignment: .topTrailing) {
                    if entry.favorite {
                        Image(systemName: "heart.fill").foregroundStyle(.red).padding(6).background(
                            .white, in: Circle()
                        ).padding(6)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if entry.gold {
                        Image(systemName: "star.circle.fill").font(.title2).foregroundStyle(.orange)
                            .background(.white, in: Circle()).padding(6).accessibilityLabel("金星周章")
                    }
                }
            Text(entry.title).font(.themeBody.weight(.medium))
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2).padding(.horizontal, 10)
            Text(entry.date == nil ? "此前已抵达" : entry.day)
                .font(.themeFootnote).foregroundStyle(.secondary).padding(.horizontal, 10).padding(
                    .bottom, 12)
        }.background(Color.themeCard, in: RoundedRectangle(cornerRadius: 12))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct JournalDetail: View {
    let entry: TravelEntry
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var open
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var failed = false
    @State private var saving = false
    @State private var saveResult: PostcardSaveResult?

    var body: some View {
        AdaptivePage(spacing: 16) {
            TravelImage(request: .init(art: entry.art, collected: true))
                .frame(maxWidth: entry.art.isStamp ? 275 : 540)
                .overlay(alignment: .topTrailing) {
                    if entry.postmarked && !typeSize.isAccessibilitySize {
                        Text("步数达标").font(.themeFootnote.weight(.semibold)).foregroundStyle(.white)
                            .padding(9).background(Color(hex: 0xaa462a), in: Capsule()).rotationEffect(
                                .degrees(9)
                            ).padding(16)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .frame(maxWidth: .infinity)
            VStack(spacing: 16) {
                Text(entry.title).font(.themePageTitle)
                Text(entry.route).font(.themeBody).foregroundStyle(.secondary)
                Text(entry.date == nil ? "此前已抵达" : entry.day).font(.themeFootnote).foregroundStyle(
                    .secondary)
                if entry.postmarked && typeSize.isAccessibilitySize {
                    Label("步数达标", systemImage: "checkmark.seal.fill")
                        .font(.themeFootnote).foregroundStyle(Color.themeAccentText)
                }
                if !entry.art.isStamp {
                    if let story = RoadStory.find(entry.storyID) {
                        NavigationLink {
                            StoryDetail(card: entry, story: story)
                        } label: {
                            Label(
                                (entry.choice == nil ? "遇见故事 · " : "回看故事 · ") + story.scene,
                                systemImage: "book.pages")
                        }
                    }
                    PostcardSaveButton(art: entry.art, busy: $saving, result: $saveResult)
                    TravelDistanceList(day: entry.day)
                }
                if !entry.isAward {
                    NavigationLink("查看这里的风景") { LandscapeDetail(place: entry.place, light: entry.art.light) }
                } else if entry.gold {
                    Label("三项挑战全部完成", systemImage: "star.circle.fill").foregroundStyle(.orange)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .pageColumn(.secondary)
        }.background(Color.themeBackground)
            .navigationTitle(entry.art.isStamp ? "旅行印章" : "旅行明信片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button {
                    entry.favorite.toggle()
                    do { try context.save() } catch {
                        context.rollback()
                        failed = true
                    }
                } label: {
                    Image(systemName: entry.favorite ? "heart.fill" : "heart")
                }.accessibilityLabel(entry.favorite ? "取消收藏" : "加入收藏")
            }
            .alert("未能保存收藏，请重试", isPresented: $failed) { Button("好", role: .cancel) {} }
            .alert(item: $saveResult) { outcome in
                if outcome == .denied {
                    return Alert(
                        title: Text(outcome.rawValue), message: Text("可在系统设置中允许步里添加照片。"),
                        primaryButton: .default(Text("去设置")) {
                            if let url = URL(string: UIApplication.openSettingsURLString) { open(url) }
                        }, secondaryButton: .cancel(Text("取消")))
                }
                return Alert(title: Text(outcome.rawValue), dismissButton: .default(Text("好")))
            }
    }
}

private struct TravelDistanceList: View {
    @Query private var records: [JournalDistance]

    init(day: String) {
        _records = Query(filter: #Predicate<JournalDistance> { $0.day == day })
    }

    var body: some View {
        let totals = Dictionary(grouping: records, by: \.route).mapValues { $0.reduce(0) { $0 + $1.meters } }
        if !totals.isEmpty {
            VStack(spacing: 10) {
                LabeledContent("当天旅行里程", value: Formatters.distance(totals.values.reduce(0, +))).font(
                    .themeSectionTitle)
                ForEach(totals.keys.sorted(), id: \.self) { name in
                    LabeledContent(name, value: Formatters.distance(totals[name] ?? 0)).font(.themeBody)
                }
            }.padding().background(Color.themeCard, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}
