// 根据当前有效目标、今日运动与休息状态显示伙伴数据。
// 依赖 SwiftUI 和当前页面的展示数据。
// 由上层页面提供数据与操作。

import SwiftUI

struct CompanionTodayCard: View {
    let companion: Companion?
    let route: Route?
    let companionDistance: Double
    let currentCompanionProgress: CompanionRouteProgress?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.pageMetrics) private var pageMetrics

    private var companionTodayDistance: Double {
        max(currentCompanionProgress?.todayMovement ?? 0, 0)
    }

    private var companionTodaySteps: Int {
        Int((companionTodayDistance / CompanionProgressCalculator.metersPerStep).rounded())
    }

    private var companionDailyTarget: Int {
        guard let companion else { return 6000 }
        if companion.mode == .fixed { return companion.dailySteps }
        return currentCompanionProgress?.todayTargetSteps ?? 0
    }

    private var isRestingWithoutYesterdayData: Bool {
        companion?.mode == .shadow && currentCompanionProgress?.todayTargetResolved != true
    }

    private var hasReachedRouteEnd: Bool {
        guard let route, route.totalDistance > 0 else { return false }
        return companionDistance >= route.totalDistance - 0.5
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("伙伴今日")
                .font(.themeSectionTitle)
                .foregroundStyle(Color.themeSecondaryText)

            if hasReachedRouteEnd {
                todayNotice(
                    icon: "flag.checkered",
                    title: "已到达终点，伙伴休息中",
                    caption: "想让它继续走，可以在「调整伙伴位置」里把它拉回中途。"
                )
            } else if isRestingWithoutYesterdayData {
                todayNotice(
                    icon: "moon.zzz.fill",
                    title: "昨天没有步数记录，伙伴今天休息",
                    caption: "明天读到步数后它会照常出发。"
                )
            } else {
                let stack = typeSize >= .xxLarge || pageMetrics.contentWidth < 340
                let layout = stack
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                layout {
                    todayMetric(
                        title: "步数",
                        value: Formatters.steps(companionTodaySteps),
                        caption: "目标 \(Formatters.steps(companionDailyTarget)) · 还需 \(Formatters.steps(max(companionDailyTarget - companionTodaySteps, 0)))",
                        valueColor: Color.themeAccentText
                    )
                    if !stack { Divider().frame(height: 46) }
                    todayMetric(
                        title: "距离",
                        value: "\(Formatters.kilometers(companionTodayDistance)) km",
                        caption: CompanionProgressCalculator.activeTimeText,
                        valueColor: Color.themePrimaryText
                    )
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }

    private func todayNotice(icon: String, title: String, caption: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(Color.themeAccentText)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(Color.themePrimaryText)
                Text(caption)
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeTertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func todayMetric(
        title: String,
        value: String,
        caption: String,
        valueColor: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.themeFootnote)
                .foregroundStyle(Color.themeSecondaryText)
            Text(value)
                .font(.themeMetricMedium)
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(caption)
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }


}
