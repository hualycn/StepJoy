//
//  ExtraWidgetViews.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：「下一站」「近 7 天」「换条线路走」三个 P1 组件的视图。
//  依赖：SwiftUI、WidgetTheme、WidgetSnapshot、WidgetCommonViews。
//  被谁使用：NextStopWidget / WeeklyWidget / RoutePickerWidget、App 的 DEBUG 组件预览页。
//

import SwiftUI

// MARK: - 下一站（小）

struct NextStopSmallView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        if !snapshot.isAuthorized {
            WidgetUnauthorizedView()
        } else if let journey = snapshot.journey {
            content(journey)
        } else {
            WidgetNoRouteView()
        }
    }

    private func content(_ journey: JourneySnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "下一站", trailing: journey.routeEmoji)

            Spacer(minLength: 4)

            Text(nodeText(journey))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(WidgetTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(distanceValue(journey))
                    .font(.system(size: 26, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(WidgetTheme.accentText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(distanceUnit(journey))
                    .font(.system(size: WidgetFont.body))
                    .foregroundStyle(WidgetTheme.inkSoft)
            }

            WidgetProgressBar(fraction: journey.segmentProgress, height: 5)
                .padding(.top, 3)

            Spacer(minLength: 4)

            Text(footText(journey))
                .font(.system(size: WidgetFont.caption))
                .foregroundStyle(WidgetTheme.inkFaint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func nodeText(_ journey: JourneySnapshot) -> String {
        guard !journey.isFinished else { return "🏁 终点 \(journey.toNode ?? journey.routeName)" }
        guard let to = journey.toNode else { return journey.routeName }
        return "\(journey.toEmoji ?? "") \(to)"
    }

    private func distanceValue(_ journey: JourneySnapshot) -> String {
        if journey.isFinished { return "100" }
        let remaining = max(journey.remainingToNextM, 0)
        if remaining < 1000 { return "\(Int(remaining.rounded()))" }
        return Formatters.kilometers(remaining)
    }

    private func distanceUnit(_ journey: JourneySnapshot) -> String {
        if journey.isFinished { return "%" }
        return max(journey.remainingToNextM, 0) < 1000 ? "m" : "km"
    }

    private func footText(_ journey: JourneySnapshot) -> String {
        if journey.isFinished { return "整条线路已走完" }
        return "\(journey.routeName) · 本段已走 \(Formatters.kilometers(journey.segmentDoneM)) km"
    }
}

// MARK: - 近 7 天（中）

struct WeeklyMediumView<Toggle: View>: View {
    let snapshot: WidgetSnapshot
    let context: WidgetRenderContext
    @ViewBuilder var toggle: () -> Toggle

    var body: some View {
        if !snapshot.isAuthorized {
            WidgetUnauthorizedView()
        } else if knownDays.isEmpty {
            WidgetEmptyView(
                symbol: "chart.bar",
                title: "暂无近 7 天数据",
                detail: "打开步里同步一次，或在 App 里下拉刷新"
            )
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("近 7 天")
                    .font(.system(size: WidgetFont.title, weight: .semibold))
                    .foregroundStyle(WidgetTheme.ink)
                Text(context.weeklyMetric.title)
                    .font(.system(size: WidgetFont.caption, weight: .semibold))
                    .foregroundStyle(WidgetTheme.accentText)
                Spacer(minLength: 4)
                toggle()
            }

            Text(summaryText)
                .font(.system(size: WidgetFont.footnote))
                .foregroundStyle(WidgetTheme.inkSoft)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            chart

            Text(noteText)
                .font(.system(size: WidgetFont.caption))
                .foregroundStyle(WidgetTheme.inkFaint)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }

    private var chart: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(snapshot.weekly) { day in
                VStack(spacing: 3) {
                    Text(barValueText(day))
                        .font(.system(size: 9.5))
                        .foregroundStyle(isHighlighted(day) ? WidgetTheme.accentText : WidgetTheme.inkSoft)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .frame(height: 12)

                    RoundedRectangle(cornerRadius: 3)
                        .fill(isHighlighted(day) ? WidgetTheme.accent : WidgetTheme.accent.opacity(0.28))
                        .frame(width: 13, height: day.hasData ? barHeight(day) : 0)
                        .frame(height: 38, alignment: .bottom)

                    Text(WidgetFormat.weekday(day.date))
                        .font(.system(size: 9.5))
                        .foregroundStyle(WidgetTheme.inkFaint)
                        .frame(height: 12)
                }
                .frame(maxWidth: .infinity)
            }
        }
        // 参考线（虚线）：步数页签是每日目标，距离页签是 7 天日均。
        // 位置与柱区对齐：柱列自上而下是「数值 12 + 间距 3 + 柱区 38 + 间距 3 + 星期 12」。
        .overlay(alignment: .topLeading) {
            if referenceRatio > 0, referenceRatio <= 1 {
                WidgetDashedLine()
                    .stroke(
                        WidgetTheme.inkFaint.opacity(0.7),
                        style: StrokeStyle(lineWidth: 1, dash: [3, 3])
                    )
                    .frame(height: 1)
                    .padding(.top, 15 + (1 - referenceRatio) * 38)
                    .allowsHitTesting(false)
            }
        }
    }

    /// 参考值相对量程的比例（>1 表示参考线在图外，不画）。
    private var referenceRatio: Double {
        guard scaleMax > 0 else { return 0 }
        return referenceValue / scaleMax
    }

    private func metricValue(_ day: WeeklyDaySnapshot) -> Double {
        context.weeklyMetric == .steps ? Double(day.steps) : day.distanceM
    }

    private var referenceValue: Double {
        switch context.weeklyMetric {
        case .steps: return Double(snapshot.today.goal)
        case .distance: return averageDistance
        }
    }

    private var knownDays: [WeeklyDaySnapshot] { snapshot.weekly.filter(\.hasData) }

    private var averageDistance: Double {
        guard !knownDays.isEmpty else { return 0 }
        return snapshot.weekly.reduce(0) { $0 + $1.distanceM } / Double(knownDays.count)
    }

    private var scaleMax: Double {
        max(snapshot.weekly.map(metricValue).max() ?? 0, referenceValue)
    }

    private func barHeight(_ day: WeeklyDaySnapshot) -> CGFloat {
        guard scaleMax > 0 else { return 3 }
        return max(CGFloat(metricValue(day) / scaleMax) * 38, 3)
    }

    private func isHighlighted(_ day: WeeklyDaySnapshot) -> Bool {
        guard referenceValue > 0 else { return false }
        return metricValue(day) >= referenceValue
    }

    private func barValueText(_ day: WeeklyDaySnapshot) -> String {
        guard day.hasData else { return "—" }
        return context.weeklyMetric == .steps
            ? Formatters.steps(day.steps)
            : Formatters.kilometers(day.distanceM)
    }

    private var summaryText: String {
        switch context.weeklyMetric {
        case .steps:
            let total = snapshot.weekly.reduce(0) { $0 + $1.steps }
            let average = knownDays.isEmpty ? 0 : total / knownDays.count
            return "合计 \(Formatters.steps(total)) 步 · 日均 \(Formatters.steps(average)) 步"
        case .distance:
            let total = snapshot.weekly.reduce(0) { $0 + $1.distanceM }
            return "合计 \(Formatters.kilometers(total)) km · 日均 \(Formatters.kilometers(averageDistance)) km"
        }
    }

    private var noteText: String {
        switch context.weeklyMetric {
        case .steps:
            return "柱上数字为当日步数，虚线为每日目标 \(Formatters.steps(snapshot.today.goal)) 步"
        case .distance:
            return "柱上数字为当日距离（km），虚线为 7 天日均"
        }
    }
}

/// 图表参考线用的横线形状。
private struct WidgetDashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

// MARK: - 换条线路走（中）

struct RoutePickerMediumView: View {
    let snapshot: WidgetSnapshot
    /// 每行的跳转地址（组件里用 Link，App 预览里传 nil）。
    var pickerURL: URL? = URL(string: "stepjoy://routes/picker")

    var body: some View {
        if snapshot.routeCandidates.isEmpty {
            WidgetNoRouteView()
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("换条线路走")
                .font(.system(size: WidgetFont.title, weight: .semibold))
                .foregroundStyle(WidgetTheme.ink)

            ForEach(snapshot.routeCandidates.prefix(3)) { candidate in
                row(candidate)
            }

            Spacer(minLength: 0)

            Text("每条线路的进度独立保存，切换不会丢")
                .font(.system(size: WidgetFont.caption))
                .foregroundStyle(WidgetTheme.inkFaint)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }

    @ViewBuilder
    private func row(_ candidate: RouteCandidateSnapshot) -> some View {
        if let pickerURL {
            Link(destination: pickerURL) { rowContent(candidate) }
        } else {
            rowContent(candidate)
        }
    }

    private func rowContent(_ candidate: RouteCandidateSnapshot) -> some View {
        HStack(spacing: 8) {
            Text(candidate.emoji)
                .font(.system(size: 15))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(candidate.name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(WidgetTheme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if candidate.isCurrent {
                        Text("当前")
                            .font(.system(size: 9))
                            .foregroundStyle(WidgetTheme.accentText)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(WidgetTheme.accent.opacity(0.16))
                            .clipShape(Capsule())
                    }
                }
                WidgetProgressBar(
                    fraction: candidate.percent,
                    tint: candidate.percent >= 1 ? WidgetTheme.leadGreen : WidgetTheme.accent,
                    height: 4
                )
            }

            Text("\(Formatters.percentText(candidate.percent * 100))%")
                .font(.system(size: WidgetFont.body, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(WidgetTheme.accentText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
