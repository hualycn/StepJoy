//
//  WeeklyTrendCard.swift
//  StepJoy
//
//  职责：首页「近 7 天」卡（步数/距离双页签 + 柱状图 + 合计/日均）。
//       HomeTab 保留指标选择，卡片根据可用空间呈现图表或每日读数。
//  依赖：Theme、Formatters、ProgressTrack、DailyStepRecord。
//  被谁使用：HomeTab。
//

import SwiftUI

struct WeeklyTrendCard: View {
    let weeklyData: [DailyStepRecord]
    let dailyStepGoal: Int
    let isLoading: Bool
    @Binding var weeklyMetric: WeeklyMetric
    @Environment(\.dynamicTypeSize) private var typeSize

    // MARK: - 近 7 天

    /// 近 7 天卡：同一份周数据按「步数 / 距离」两张页签切换。
    /// 两张页签都先说清楚数字（柱上每天的具体值 + 标题下的合计/日均），柱形只作为趋势的辅助表达。
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Text("近 7 天").font(.themeSectionTitle).fixedSize()
                    Spacer(minLength: 8)
                    weeklyMetricTabs.fixedSize()
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("近 7 天").font(.themeSectionTitle)
                    weeklyMetricTabs
                }
            }

            if weeklyItems.isEmpty {
                // 首帧还没读到健康数据时给一句说明，避免卡片只剩一个标题。
                Text(isLoading ? "正在读取「健康」数据…" : "暂无近 7 天数据，下拉刷新试试")
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 18)
            } else {
                Text(weeklySummaryText)
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
                    .monospacedDigit()

                if typeSize.isAccessibilitySize {
                    weeklyList
                } else {
                    ViewThatFits(in: .horizontal) {
                        weeklyChart(font: .themeCaption, spacing: 4)
                        weeklyChart(font: .caption2, spacing: 2)
                        weeklyList
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
    }

    /// 指标页签（步数 / 距离）：胶囊底槽里一颗药丸，点击即切换整卡口径。
    /// 选中态用「实色底 + 页面底色文字」：亮色模式下是深橙底浅字、暗色模式下是浅橙底深字，两种模式都够对比度。
    private var weeklyMetricTabs: some View {
        HStack(spacing: 2) {
            ForEach(WeeklyMetric.allCases) { metric in
                let isSelected = weeklyMetric == metric
                Button {
                    guard !isSelected else { return }
                    withAnimation(.easeInOut(duration: 0.18)) { weeklyMetric = metric }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: metric.symbol)
                            .font(.system(size: 10, weight: .bold))
                        Text(metric.title)
                            .font(.themeCaption.weight(.semibold))
                    }
                    .foregroundStyle(isSelected ? Color.themeBackground : Color.themeSecondaryText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(isSelected ? Color.themeAccentText : Color.clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("近 7 天\(metric.title)")
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.themeTrack))
    }

    /// 柱状图：每根柱子顶部标出当天的具体数字，底部是星期，参考线随页签改变含义。
    private func weeklyChart(font: Font, spacing: CGFloat) -> some View {
        let items = Array(weeklyItems.enumerated())
        let labels = items.map { barValueText(for: $0.element) }
        let widestLabel = labels.max { $0.count < $1.count } ?? ""
        return Grid(horizontalSpacing: spacing, verticalSpacing: 4) {
            GridRow {
                ForEach(items, id: \.offset) { index, item in
                    // 每列为当周最长读数预留空间，柱、数值和星期保持对齐。
                    ZStack {
                        Text(widestLabel).hidden()
                        Text(labels[index])
                            .foregroundStyle(item.isToday ? Color.themeAccentText : Color.themeSecondaryText)
                    }
                    .font(font)
                    .monospacedDigit()
                    .fixedSize()
                    .frame(maxWidth: .infinity)
                }
            }

            weeklyPlot(items: items, spacing: spacing)
                .gridCellUnsizedAxes(.horizontal)

            GridRow {
                ForEach(items, id: \.offset) { _, item in
                    Text(item.weekday)
                        .font(.themeCaption)
                        .foregroundStyle(item.isToday ? Color.themeAccentText : Color.themeTertiaryText)
                        .fixedSize()
                        .frame(maxWidth: .infinity)
                }
            }

            Text(weeklyChartNote)
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
                .gridCellUnsizedAxes(.horizontal)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(weeklyAccessibilityLabel(showsReferenceLine: true))
    }

    private func weeklyPlot(items: [(offset: Int, element: WeeklyBarItem)], spacing: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: spacing) {
            ForEach(items, id: \.offset) { _, item in
                RoundedRectangle(cornerRadius: 3)
                    .fill(isHighlighted(item) ? Color.themeAccent : Color.themeAccent.opacity(0.28))
                    .frame(width: 14, height: item.hasData ? barHeight(for: item) : 0)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: chartHeight, alignment: .bottom)
        .overlay(alignment: .bottom) {
            if referenceValue > 0 {
                DashedLine()
                    .stroke(Color.themeTertiaryText.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .frame(height: 1)
                    .offset(y: -goalLineHeight)
                    .allowsHitTesting(false)
            }
        }
    }

    private var weeklyList: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(weeklyItems.enumerated()), id: \.offset) { _, item in
                let weekday = item.isToday ? "今天" : "星期\(item.weekday)"
                let value = item.hasData ? "\(barValueText(for: item)) \(weeklyMetric == .steps ? "步" : "km")" : "—"
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(weekday).fixedSize()
                        Spacer(minLength: 8)
                        Text(value).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(weekday)
                        Text(value)
                    }
                }
                .font(.themeFootnote)
                .monospacedDigit()
                .foregroundStyle(item.isToday ? Color.themeAccentText : Color.themeSecondaryText)
            }
            if weeklyMetric == .steps {
                Text("每日目标 \(Formatters.steps(dailyStepGoal)) 步")
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeTertiaryText)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(weeklyAccessibilityLabel(showsReferenceLine: false))
    }

    /// 近 7 天每天的数据（按日期升序，含今日实时值）。
    private var weeklyItems: [WeeklyBarItem] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekdayLabels = ["日", "一", "二", "三", "四", "五", "六"]

        return weeklyData.map { record in
            let weekday = calendar.component(.weekday, from: record.date)
            return WeeklyBarItem(
                steps: record.steps,
                distance: record.distance,
                weekday: weekdayLabels[weekday - 1],
                isToday: calendar.isDate(record.date, inSameDayAs: today),
                hasData: record.hasData
            )
        }
    }

    /// 当前页签下某一天的量值（步数或米）。
    private func metricValue(_ item: WeeklyBarItem) -> Double {
        switch weeklyMetric {
        case .steps: return Double(item.steps)
        case .distance: return item.distance
        }
    }

    /// 参考线取值：步数 = 每日目标；距离 = 近 7 天日均（随页签切换）。
    private var referenceValue: Double {
        switch weeklyMetric {
        case .steps: return Double(dailyStepGoal)
        case .distance: return weeklyAverageDistance
        }
    }

    /// 柱高公共量程：取「7 天最大值」与「参考值」中较大者，保证参考线永远落在图内。
    private var weeklyScaleMax: Double {
        max(weeklyItems.map(metricValue).max() ?? 0, referenceValue)
    }

    private var weeklyTotalSteps: Int {
        weeklyItems.reduce(0) { $0 + $1.steps }
    }

    private var weeklyTotalDistance: Double {
        weeklyItems.reduce(0) { $0 + $1.distance }
    }

    private var knownDayCount: Int { weeklyItems.filter(\.hasData).count }

    private var weeklyAverageSteps: Int {
        guard knownDayCount > 0 else { return 0 }
        return Int((Double(weeklyTotalSteps) / Double(knownDayCount)).rounded())
    }

    private var weeklyAverageDistance: Double {
        guard knownDayCount > 0 else { return 0 }
        return weeklyTotalDistance / Double(knownDayCount)
    }

    /// 标题下的合计/日均：数字口径与当前页签一致。
    private var weeklySummaryText: String {
        switch weeklyMetric {
        case .steps:
            return "合计 \(Formatters.steps(weeklyTotalSteps)) 步 · 日均 \(Formatters.steps(weeklyAverageSteps)) 步"
        case .distance:
            return "合计 \(Formatters.kilometers(weeklyTotalDistance)) km · 日均 \(Formatters.kilometers(weeklyAverageDistance)) km"
        }
    }

    /// 图下注解：说明柱上数字的口径与虚线含义（两张页签的虚线含义不同，必须写清楚）。
    private var weeklyChartNote: String {
        switch weeklyMetric {
        case .steps:
            return "柱上数字为当日步数，虚线为每日目标 \(Formatters.steps(dailyStepGoal)) 步"
        case .distance:
            return "柱上数字为当日距离（km），虚线为 7 天日均"
        }
    }

    /// 柱上数字：步数带千分位，距离保留一位小数（单位 km 写在图下注解里）。
    private func barValueText(for item: WeeklyBarItem) -> String {
        guard item.hasData else { return "—" }
        switch weeklyMetric {
        case .steps: return Formatters.steps(item.steps)
        case .distance: return Formatters.kilometers(item.distance)
        }
    }

    /// 达到参考值的柱子用实色，其余用淡色（步数 = 达标，距离 = 高于日均）。
    private func isHighlighted(_ item: WeeklyBarItem) -> Bool {
        guard referenceValue > 0 else { return false }
        return metricValue(item) >= referenceValue
    }

    private func barHeight(for item: WeeklyBarItem) -> CGFloat {
        guard weeklyScaleMax > 0 else { return 4 }
        return max(CGFloat(metricValue(item) / weeklyScaleMax) * chartHeight, 4)
    }

    private func weeklyAccessibilityLabel(showsReferenceLine: Bool) -> String {
        let unit = weeklyMetric == .steps ? "步" : "公里"
        let days = weeklyItems.map { item in
            let weekday = item.isToday ? "今天" : "星期\(item.weekday)"
            return item.hasData ? "\(weekday) \(barValueText(for: item)) \(unit)" : "\(weekday) 无数据"
        }
        let reference = weeklyMetric == .steps
            ? "每日目标 \(Formatters.steps(dailyStepGoal)) 步"
            : "近 7 天日均 \(Formatters.kilometers(weeklyAverageDistance)) 公里"
        let line = showsReferenceLine ? "虚线为" : ""
        return "近 7 天\(weeklyMetric.title)，\(weeklySummaryText)。\(line)\(reference)。" + days.joined(separator: "，")
    }

    /// 图表可用柱高（不含底部星期标签与柱上数字）
    private var chartHeight: CGFloat { 44 }

    /// 参考线相对底部的像素高度
    private var goalLineHeight: CGFloat {
        guard weeklyScaleMax > 0 else { return 0 }
        return CGFloat(referenceValue / weeklyScaleMax) * chartHeight
    }
}

/// 近 7 天柱状图的一天：原始值 + 展示用标签（步数与距离同源，切换页签不重新取数）。
private struct WeeklyBarItem {
    let steps: Int
    let distance: Double
    let weekday: String
    let isToday: Bool
    let hasData: Bool
}

/// 近 7 天卡可切换的指标页签。
enum WeeklyMetric: String, CaseIterable, Identifiable {
    case steps
    case distance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .steps: return "步数"
        case .distance: return "距离"
        }
    }

    var symbol: String {
        switch self {
        case .steps: return "figure.walk"
        case .distance: return "ruler"
        }
    }
}

/// 虚线（用于图表基准线：步数 = 每日目标，距离 = 7 天日均）。
private struct DashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
