import SwiftUI

/// 线路页顶部的当前旅程。只有切换按钮可以打开线路库。
struct CurrentJourneyCard: View {
    let route: Route
    let nodes: [NodeDisplayItem]
    let doneDistance: Double
    let averageDailyDistance: Double
    let onSwitch: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    private var title: String {
        guard let chapter = route.chapterInfo else { return route.name }
        return "\(chapter.parentName) · 第 \(chapter.index) 章"
    }

    private var endpoints: String? {
        if route.chapterInfo != nil, route.chapterTitle != route.name {
            return route.chapterTitle.replacingOccurrences(of: "→", with: " → ")
        }
        guard nodes.count >= 2, let start = nodes.first, let end = nodes.last else { return nil }
        if start.name == end.name { return "起终点 · \(start.name)" }
        // 城市线路用「成都 → 拉萨」，具体地标保留在地图和节点时间线上。
        let from = start.name.prefix { $0 != "·" }
        let to = end.name.prefix { $0 != "·" }
        return from == to ? "\(start.name) → \(end.name)" : "\(from) → \(to)"
    }

    var body: some View {
        let progress = route.overallProgressFraction(doneDistance: doneDistance)
        let action = progress >= 1 ? "开启新旅程" : "切换线路"
        let estimate = CompletionEstimator.text(
            remainingDistance: route.totalDistance - doneDistance,
            averageDailyDistance: averageDailyDistance
        )
        VStack(spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    routeIdentity
                    Spacer(minLength: 0)
                    switchButton(action)
                }
                VStack(alignment: .leading, spacing: 8) {
                    routeIdentity
                    switchButton(action).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }

            ProgressTrack(progress: progress, minimumFillWidth: 4)

            if typeSize.isAccessibilitySize {
                VStack(spacing: 10) { metrics(progress, estimate: estimate, stacked: true) }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { metrics(progress, estimate: estimate, stacked: false) }
                    VStack(spacing: 10) { metrics(progress, estimate: estimate, stacked: true) }
                }
            }
        }
        .padding(16)
        .background(Color.themeCard, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
        .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 2)
    }

    private var routeIdentity: some View {
        HStack(spacing: 10) {
            Text(route.emoji)
                .font(.title2)
                .frame(minWidth: 44, minHeight: 44)
                .background(Color.themeAccent.opacity(0.14), in: RoundedRectangle(cornerRadius: Theme.Radius.small))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.themeSectionTitle)
                    .foregroundStyle(Color.themePrimaryText)
                    .accessibilityAddTraits(.isHeader)
                if let endpoints {
                    Text(endpoints)
                        .font(.themeFootnote)
                        .foregroundStyle(Color.themeSecondaryText)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func switchButton(_ action: String) -> some View {
        Button(action: onSwitch) {
            HStack(spacing: 5) {
                Image(systemName: "arrow.left.arrow.right")
                Text(action)
            }
            .font(.themeFootnote.weight(.semibold))
            .foregroundStyle(Color.themeAccentText)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.themeAccent.opacity(0.12), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("journey.routePicker")
        .accessibilityLabel("\(action)，当前线路\(title)")
        .accessibilityHint("打开线路库")
    }

    @ViewBuilder
    private func metrics(_ progress: Double, estimate: String, stacked: Bool) -> some View {
        metric("整体进度", value: "\(Formatters.percentText(progress * 100))%", stacked: stacked)
        metric("已走距离", value: "\(Formatters.kilometersRounded(doneDistance)) km", stacked: stacked)
        metric("预计完成", value: estimate, stacked: stacked)
    }

    private func metric(_ label: String, value: String, stacked: Bool) -> some View {
        let number = Text(value).font(.themeMetricMedium).monospacedDigit().foregroundStyle(Color.themeAccentText)
        let caption = Text(label).font(.themeFootnote).foregroundStyle(Color.themeSecondaryText)
        return Group {
            if typeSize >= .accessibility3 {
                VStack(alignment: .leading, spacing: 2) {
                    caption
                    number
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if stacked {
                LabeledContent { number } label: { caption }
            } else {
                VStack(spacing: 4) {
                    number.fixedSize(horizontal: true, vertical: false)
                    caption
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}
