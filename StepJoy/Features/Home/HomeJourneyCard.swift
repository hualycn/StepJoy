// 展示里程、与伙伴的距离、对话和完赛信息。
// 依赖 SwiftUI 和当前页面的展示数据。
// 由上层页面提供数据与操作。

import SwiftUI

struct HomeJourneyCard: View {
    let model: HomeViewModel
    let onOpenRoutePicker: () -> Void
    private var route: Route? { model.route }
    private var segment: SegmentDisplayItem? { model.segment }
    private var companion: Companion? { model.companion }
    private var companionDistance: Double { model.companionDistance }
    private var nodes: [NodeDisplayItem] { model.nodes }

    private let dialogueEngine = CompanionDialogueEngine()
    private let moodEngine = CompanionMoodEngine()
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title3) private var progressFontSize: CGFloat = 24
    @State private var dialogueVariantOffset = 0

    private var companionMood: CompanionMood {
        moodEngine.calculateMood(userDistance: model.userTotalDistance, companionDistance: companionDistance)
    }


    private func dialogueScene(for companion: Companion) -> DialogueScene {
        dialogueEngine.sceneForPosition(
            userDistance: model.userTotalDistance,
            companionDistance: companionDistance
        )
    }

    private func dialogueText(for companion: Companion) -> String {
        dialogueEngine.dialogueForPosition(
            userDistance: model.userTotalDistance,
            companionDistance: companionDistance,
            companion: companion,
            variantOffset: dialogueVariantOffset
        )
    }

    private func canCycleDialogue(for companion: Companion) -> Bool {
        dialogueEngine.dialogueLines(for: dialogueScene(for: companion), companion: companion).count > 1
    }

    private func cycleDialogue(for companion: Companion) {
        let count = dialogueEngine.dialogueLines(for: dialogueScene(for: companion), companion: companion).count
        guard count > 1 else { return }
        withAnimation(.easeInOut(duration: 0.15)) {
            dialogueVariantOffset = (dialogueVariantOffset + 1) % count
        }
    }

    var body: some View {
        if let route {
            journeyCard(route)
            if model.routeProgress >= 1 { completionCard(route) }
        } else {
            emptyRouteCard
        }
    }

    private func journeyCard(_ route: Route) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            routeHeader(route)

            if typeSize.isAccessibilitySize {
                stackedJourneyProgress
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 36) {
                        journeyRing().fixedSize()
                        journeyMetrics.fixedSize()
                    }
                    HStack(spacing: 14) {
                        journeyRing(size: 100).fixedSize()
                        journeyMetrics.fixedSize()
                    }
                    stackedJourneyProgress
                }
            }

            if let segment {
                Divider().background(Color.themeTrack)
                JourneyRail(
                    segment: segment,
                    userDistance: model.userTotalDistance,
                    companion: companion.map { ($0.name, companionDistance) }
                )
            }

            if let companion {
                Divider().background(Color.themeTrack)
                CompanionDialogueBubble(
                    companion: companion,
                    mood: companionMood,
                    text: dialogueText(for: companion),
                    onTap: canCycleDialogue(for: companion) ? { cycleDialogue(for: companion) } : nil,
                    backgroundColor: .clear
                )
                .onChange(of: dialogueScene(for: companion)) { _, _ in
                    dialogueVariantOffset = 0
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        .shadow(color: .black.opacity(0.05), radius: 12, x: 0, y: 5)
    }

    private func routeHeader(_ route: Route) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                routeSummary(route).fixedSize()
                Spacer(minLength: 8)
                switchRouteButton.fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) {
                routeSummary(route)
                switchRouteButton
            }
        }
    }

    private func routeSummary(_ route: Route) -> some View {
        HStack(spacing: 12) {
            Text(route.emoji)
                .font(.system(size: 24))
                .frame(width: 46, height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(
                            LinearGradient(
                                colors: [Color.themeAccent.opacity(0.24), Color.themeAccent.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(route.name).font(.themeSectionTitle)
                Text("已走 \(Formatters.kilometers(model.userTotalDistance)) / \(Formatters.kilometers(route.totalDistance)) km")
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
            }
        }
    }

    private var switchRouteButton: some View {
        Button(action: onOpenRoutePicker) {
            Text("切换")
                .font(.themeFootnote.weight(.semibold))
                .foregroundStyle(Color.themeAccentText)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.themeAccent.opacity(0.12))
                .clipShape(Capsule())
                .contentShape(Rectangle().inset(by: -9))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("切换线路")
    }

    private var stackedJourneyProgress: some View {
        VStack(alignment: .leading, spacing: 12) {
            journeyRing().frame(maxWidth: .infinity)
            journeyMetrics
        }
    }

    private var journeyMetrics: some View {
        VStack(alignment: .leading, spacing: 10) {
            metricBlock(
                symbol: "flag.checkered",
                tint: Color.themeLeadGreen,
                title: "已点亮节点",
                value: litNodeText
            )
            metricBlock(
                symbol: "mappin.and.ellipse",
                tint: Color.themeAccentText,
                title: "距终点",
                value: Formatters.distance(remainingDistance)
            )
            metricBlock(
                symbol: companion == nil ? "figure.walk" : "pawprint.fill",
                tint: companionGap.tint,
                title: companion == nil ? "今日步数" : "伙伴差距",
                value: companion == nil ? model.todayStepsText : companionGap.value,
                valueColor: companionGap.valueColor
            )
        }
    }

    private func journeyRing(size: CGFloat = 110) -> some View {
        let companionSize = size - 26
        return VStack(spacing: 6) {
            VStack(spacing: 4) {
                ZStack {
                    ProgressRing(progress: model.routeProgress, size: size, lineWidth: 10)

                    if companion != nil {
                        ProgressRing(
                            progress: companionProgress,
                            colors: [
                                Color.themeCompanionMarker,
                                Color.themeCompanionMarker.opacity(0.7),
                                Color.themeCompanionMarker
                            ],
                            size: companionSize,
                            lineWidth: 9
                        )
                    }

                    if !typeSize.isAccessibilitySize {
                        journeyProgressText
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .frame(width: (companion == nil ? size : companionSize) - 10)
                    }
                }
                if typeSize.isAccessibilitySize { journeyProgressText }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                companion == nil
                ? "本线路你已完成 \(Formatters.percentText(model.routeProgress * 100))%"
                : "本线路你已完成 \(Formatters.percentText(model.routeProgress * 100))%，\(companionNameText)已完成 \(Formatters.percentText(companionProgress * 100))%"
            )

            HStack(spacing: 10) {
                ringLegendDot(color: Color.themeAccentText, text: "你")
                if companion != nil {
                    ringLegendDot(color: Color.themeCompanionMarker, text: companionNameText)
                }
            }
        }
    }

    private var journeyProgressText: some View {
        VStack(spacing: 0) {
            Text("\(Formatters.percentText(model.routeProgress * 100))%")
                .font(.system(size: progressFontSize, weight: .bold))
                .foregroundStyle(Color.themeAccentText)
                .monospacedDigit()
            Text("已完成")
                .font(.themeCaption)
                .foregroundStyle(Color.themeSecondaryText)
        }
    }

    private func ringLegendDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
        }
    }

    private var companionNameText: String { companion?.name ?? "伙伴" }

    private func metricBlock(
        symbol: String,
        tint: Color,
        title: String,
        value: String,
        valueColor: Color? = nil
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(tint.opacity(0.14))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeSecondaryText)
                Text(value)
                    .font(.themeBody.weight(.bold))
                    .foregroundStyle(valueColor ?? Color.themePrimaryText)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var companionProgress: Double {
        guard let route, route.totalDistance > 0 else { return 0 }
        return min(max(companionDistance / route.totalDistance, 0), 1)
    }

    private var remainingDistance: Double {
        guard let route else { return 0 }
        return max(route.totalDistance - model.userTotalDistance, 0)
    }

    private var litNodeText: String {
        let total = RouteDisplayBuilder.litNodeTotal(nodes)
        guard total > 0 else { return "—" }
        return "\(RouteDisplayBuilder.litNodeCount(nodes, doneDistance: model.userTotalDistance))/\(total)"
    }

    private var companionGap: (value: String, tint: Color, valueColor: Color?) {
        guard companion != nil else { return ("", Color.themeAccentText, nil) }
        let state = CompanionGap.state(userDistance: model.userTotalDistance, companionDistance: companionDistance)
        switch state.side {
        case .tied:
            return ("并驾齐驱", Color.themeAccentText, Color.themeAccentText)
        case .user:
            return (CompanionGap.text(state), Color.themeLeadGreen, Color.themeLeadGreen)
        case .companion:
            return (CompanionGap.text(state), Color.themeAccentText, Color.themeAccentText)
        }
    }

    private var emptyRouteCard: some View {
        Button(action: onOpenRoutePicker) {
            HStack {
                Image(systemName: "map").font(.system(size: 24)).foregroundStyle(Color.themeAccentText)
                VStack(alignment: .leading, spacing: 4) {
                    Text("还没有选择线路").font(.themeSectionTitle)
                    Text("点击选择一条线路开始云旅行").font(.themeFootnote).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Color.themeTertiaryText)
            }
            .padding(16)
            .background(Color.themeCard)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.chooseRoute")
    }


    private func completionCard(_ route: Route) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("🏁").font(.system(size: 24))
                VStack(alignment: .leading, spacing: 2) {
                    Text("你走完了整条线路")
                        .font(.themeSectionTitle)
                        .foregroundStyle(Color.themePrimaryText)
                    Text(route.name)
                        .font(.themeFootnote)
                        .foregroundStyle(Color.themeSecondaryText)
                }
                Spacer(minLength: 8)
            }

            HStack(spacing: 12) {
                completionMetric(
                    title: "全程",
                    value: "\(Formatters.kilometersRounded(route.totalDistance)) km"
                )
                Divider().frame(height: 32)
                completionMetric(
                    title: "点亮节点",
                    value: litNodeText
                )
            }

            Button(action: onOpenRoutePicker) {
                Text("换一条线路继续")
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.themeAccentFill)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("换一条线路继续")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        .shadow(color: .black.opacity(0.06), radius: 12, x: 0, y: 5)
        .accessibilityElement(children: .contain)
    }

    private func completionMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.themeCaption)
                .foregroundStyle(Color.themeSecondaryText)
            Text(value)
                .font(.themeBody.weight(.bold))
                .foregroundStyle(Color.themeLeadGreen)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }


}
