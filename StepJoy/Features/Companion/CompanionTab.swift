// 伙伴形象、位置和超越记录。
// 依赖 SwiftUI 和当前页面的展示数据。
// 由上层页面提供数据与操作。

import SwiftUI

struct CompanionTab: View {
    let currentCompanionProgress: CompanionRouteProgress?
    let companion: Companion?
    let route: Route?
    let userDistance: Double
    let companionDistance: Double
    let onOpenPicker: () -> Void
    let onOpenPosition: () -> Void
    let onOpenDiary: () -> Void

    @State private var response = ""
    @State private var narrowCard = false
    @Environment(\.dynamicTypeSize) private var typeSize
    private let moodEngine = CompanionMoodEngine()

    private var stackCardContent: Bool { narrowCard || typeSize >= .xxLarge }

    private var gapState: CompanionGap.State {
        CompanionGap.state(userDistance: userDistance, companionDistance: companionDistance)
    }

    private var gapText: String {
        CompanionGap.fullText(gapState, companionName: companionNameText)
    }

    private var gapColor: Color {
        switch gapState.side {
        case .tied: return Color.themeAccentText
        case .user: return Color.themeLeadGreen
        case .companion: return Color.themeAccentText
        }
    }

    private var mood: CompanionMood {
        moodEngine.calculateMood(userDistance: userDistance, companionDistance: companionDistance)
    }

    private var routeOvertakeEvents: [OvertakeEvent] {
        guard let companion = companion, let route = route else { return [] }
        return companion.overtakeEvents.filter { $0.route.id == route.id }
    }

    private var userOvertakeCount: Int {
        routeOvertakeEvents.filter { $0.type == .userOvertakes }.count
    }

    private var companionOvertakeCount: Int {
        routeOvertakeEvents.filter { $0.type == .companionOvertakes }.count
    }

    var body: some View {
        NavigationStack {
            Group {
                if let companion = companion {
                    AdaptivePage {
                        companionInfoCard(companion)

                        if let route = route {
                            routeComparisonCard(route, companion: companion)
                        }

                        CompanionTodayCard(companion: companion, route: route, companionDistance: companionDistance,
                                           currentCompanionProgress: currentCompanionProgress)

                        actionGroupCard.pageColumn(.secondary)

                        overtakeRecordCard.pageColumn(.secondary)
                    }
                } else {
                    ScrollView {
                        emptyState
                            .padding(.horizontal, 16)
                            .frame(maxWidth: 440)
                            .frame(maxWidth: .infinity)
                    }
                    .inVisiblePane()
                }
            }
            .background(Color.themeBackground)
            .navigationTitle("伙伴")
            .navigationBarTitleDisplayMode(.inline)
        }
    }


    private func companionInfoCard(_ companion: Companion) -> some View {
        let header = stackCardContent
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 16))
        let position = stackCardContent
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))

        return VStack(alignment: .leading, spacing: 12) {
            header {
                PetAvatar(companion: companion, mood: mood, response: $response)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(companion.name)
                            .font(.themePageTitle)
                        Text(mood.emoji)
                            .font(.system(size: 17))
                        Spacer(minLength: 0)
                        Button(action: onOpenPicker) {
                            Text("更换")
                                .font(.themeFootnote.weight(.semibold))
                                .foregroundStyle(Color.themeAccentText)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.themeAccent.opacity(0.1))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("更换同行伙伴")
                    }
                    Text("\(companion.personality.title) · \(companion.mode.title)")
                        .font(.themeBody)
                        .foregroundStyle(.secondary)
                    if companion.mode == .fixed {
                        Button(action: onOpenPicker) {
                            HStack(spacing: 6) {
                                Text("每日 \(Formatters.steps(companion.dailySteps)) 步")
                                    .font(.themeFootnote)
                                    .foregroundStyle(Color.themeAccentText)
                                Text("调整")
                                    .font(.themeCaption.weight(.semibold))
                                    .foregroundStyle(Color.themeAccentText)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(Color.themeAccent.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("每日 \(Formatters.steps(companion.dailySteps)) 步，点击调整强度")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            FriendshipPanel(companion: companion, response: $response)
                .onChange(of: companion.id) { _, _ in response = "" }
            if route != nil {
                position {
                    Text(Formatters.kilometers(companionDistance))
                        .font(.themeMetricHero)
                        .foregroundStyle(Color.themeAccentText)
                        .monospacedDigit()
                    Text("km · 当前所在位置")
                        .font(.themeFootnote)
                        .foregroundStyle(Color.themeSecondaryText)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("伙伴当前在 \(Formatters.kilometers(companionDistance)) 公里处")
            }

            HStack {
                Image(systemName: "heart.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.themeAccentText)
                Text(moodEngine.moodDescription(mood, companionName: companion.name, gap: gapState.signedGap))
                    .font(.themeFootnote)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: Bool.self) { $0.size.width < 296 } action: { narrowCard = $0 }
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
        .shadow(color: .black.opacity(0.06), radius: 14, x: 0, y: 6)
    }


    private func routeComparisonCard(_ route: Route, companion: Companion) -> some View {
        let window = GapTrackWindow.make(
            userDistance: userDistance,
            companionDistance: companionDistance,
            totalDistance: route.totalDistance
        )
        let markerInset: CGFloat = 20
        let header = stackCardContent
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))

        return VStack(alignment: .leading, spacing: 14) {
            header {
                Text(route.name).font(.themeSectionTitle).foregroundStyle(Color.themePrimaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(gapText).font(.themeBody.weight(.semibold)).foregroundStyle(gapColor)
            }

            GeometryReader { geo in
                let usableWidth = max(geo.size.width - markerInset * 2, 1)
                ZStack(alignment: .leading) {
                    ProgressTrack(progress: 0, height: 12)

                    Circle()
                        .fill(Color.themeCompanionMarker)
                        .frame(width: 28, height: 28)
                        .overlay(Circle().stroke(Color.themeCard, lineWidth: 3))
                        .overlay(
                            Image(systemName: "pawprint.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Color.themePrimaryText.opacity(0.6))
                        )
                        .offset(x: markerInset + CGFloat(window.ratio(for: companionDistance)) * usableWidth - 14)
                        .zIndex(1)

                    Circle()
                        .fill(Color.themeAccentFill)
                        .frame(width: 38, height: 38)
                        .overlay(Circle().stroke(Color.themeCard, lineWidth: 4))
                        .overlay(
                            Image(systemName: "person.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                        )
                        .offset(x: markerInset + CGFloat(window.ratio(for: userDistance)) * usableWidth - 19)
                        .zIndex(2)
                }
            }
            .frame(height: 38)
            .padding(.horizontal, 4)

            HStack(spacing: 12) {
                comparisonTag(isUser: userDistance <= companionDistance, companion: companion)
                Spacer(minLength: 0)
                comparisonTag(isUser: userDistance > companionDistance, companion: companion)
            }

            header {
                Text(window.isZoomed
                     ? "\(Formatters.distance(window.start)) – \(Formatters.distance(window.end))"
                     : "起点 0 km")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("全程 \(Formatters.kilometersRounded(route.totalDistance)) km")
            }
            .font(.themeFootnote)
            .foregroundStyle(Color.themeSecondaryText)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Color.themeCard))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(comparisonAccessibilityText(window: window))
    }

    private func comparisonTag(isUser: Bool, companion: Companion) -> some View {
        HStack(spacing: 4) {
            if isUser {
                Image(systemName: "person.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.themeAccentText)
                Text("你")
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeSecondaryText)
            } else {
                Text(companion.type.emoji)
                    .font(.system(size: 12))
                Text(companion.name)
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeSecondaryText)
            }
            Text(Formatters.distance(isUser ? userDistance : companionDistance))
                .font(.themeCaption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Color.themePrimaryText)
        }
        .lineLimit(1)
    }

    private func comparisonAccessibilityText(window: GapTrackWindow) -> String {
        let zoomNote = window.isZoomed ? "，当前为局部放大显示" : ""
        return "你已走 \(Formatters.distance(userDistance))，\(companionNameText)已走 \(Formatters.distance(companionDistance))，\(gapText)\(zoomNote)"
    }

    private var companionNameText: String {
        companion?.name ?? "伙伴"
    }


    private var actionGroupCard: some View {
        VStack(spacing: 0) {
            if route != nil {
                actionRow(
                    icon: "location.circle.fill",
                    title: "调整伙伴位置",
                    subtitle: "回到起点 / 和我平齐 / 微调",
                    action: onOpenPosition
                )
                Divider()
                    .background(Color.themeTrack)
                    .padding(.leading, 48)
            }
            actionRow(
                icon: "book.fill",
                title: "旅行日记",
                subtitle: "伙伴记录的旅途故事",
                action: onOpenDiary
            )
        }
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }

    private func actionRow(
        icon: String,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(Color.themeAccentText)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.themeBody.weight(.semibold))
                    Text(subtitle)
                        .font(.themeFootnote)
                        .foregroundStyle(Color.themeSecondaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.themeTertiaryText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
    }


    private var overtakeRecordCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("超越记录")
                .font(.themeSectionTitle)
            HStack(spacing: 20) {
                VStack(spacing: 4) {
                    Text("\(userOvertakeCount)")
                        .font(.themeMetricMedium)
                        .foregroundStyle(Color.themeLeadGreen)
                    Text("你超越伙伴")
                        .font(.themeCaption)
                        .foregroundStyle(.secondary)
                }
                Divider()
                    .frame(height: 40)
                VStack(spacing: 4) {
                    Text("\(companionOvertakeCount)")
                        .font(.themeMetricMedium)
                        .foregroundStyle(Color.themeAccentText)
                    Text("伙伴超越你")
                        .font(.themeCaption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            if let latest = routeOvertakeEvents.sorted(by: { $0.date > $1.date }).first {
                HStack {
                    Image(systemName: latest.type == .userOvertakes ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                        .foregroundStyle(latest.type == .userOvertakes ? .green : Color.themeAccent)
                    Text(latest.type.title)
                        .font(.themeFootnote)
                    Spacer()
                    Text(latest.date, style: .relative)
                        .font(.themeCaption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 4)
            }
        }
        .padding(14)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }


    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "pawprint")
                .font(.system(size: 48))
                .foregroundStyle(Color.themeAccent.opacity(0.5))
            Text("还没有同行伙伴")
                .font(.themeSectionTitle)
            Text("选择一个伙伴，和你一起走线路")
                .font(.themeBody)
                .foregroundStyle(.secondary)
            Button(action: onOpenPicker) {
                Text("选择伙伴")
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .background(Color.themeAccentFill)
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .padding(.vertical, 60)
    }
}
