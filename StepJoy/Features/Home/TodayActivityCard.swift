// 展示今日健康读数及目标进度，不用过期步数冒充今天的数据。
// 依赖 SwiftUI 和当前页面的展示数据。
// 由上层页面提供数据与操作。

import SwiftUI

struct TodayActivityCard: View {
    let model: HomeViewModel
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    Text("今日步数").font(.themeSectionTitle).fixedSize()
                    Spacer(minLength: 8)
                    goalButton.fixedSize()
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("今日步数").font(.themeSectionTitle)
                    goalButton
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    todayTotal.fixedSize()
                    Spacer(minLength: 8)
                    goalRemaining.fixedSize()
                }
                VStack(alignment: .leading, spacing: 4) {
                    todayTotal
                    goalRemaining
                }
            }

            goalProgressBar

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    secondaryMetrics.fixedSize()
                    Spacer(minLength: 8)
                    syncTime.fixedSize()
                }
                VStack(alignment: .leading, spacing: 4) {
                    secondaryMetrics
                    syncTime
                }
            }

            if !model.isLoading, model.todaySteps > 0, model.todayDistance < 1 {
                Text("今天的步数没有对应的「步行 + 跑步距离」（例如跑步机、室内走动），所以线路暂时不会前进。")
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeAccentText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("距离来自「健康」，消耗和时长按步数估算。")
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
    }

    private var goalButton: some View {
        Button(action: onOpenSettings) {
            HStack(spacing: 4) {
                Text("目标 \(Formatters.steps(model.dailyStepGoal)) 步")
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
                Image(systemName: "pencil")
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeAccentText)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("修改每日步数目标")
    }

    private var todayTotal: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(displayTodaySteps)
                .font(.themeMetricLarge)
                .foregroundStyle(Color.themePrimaryText)
                .monospacedDigit()
            Text("步")
                .font(.themeFootnote)
                .foregroundStyle(Color.themeSecondaryText)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private var goalRemaining: some View {
        Text(goalRemainingValue)
            .font(.themeBody.weight(.semibold))
            .foregroundStyle(model.goalReached ? Color.themeLeadGreen : Color.themeSecondaryText)
            .monospacedDigit()
    }

    private var secondaryMetrics: some View {
        Text(secondaryMetricsText)
            .font(.themeCaption)
            .foregroundStyle(Color.themeSecondaryText)
            .monospacedDigit()
    }

    private var syncTime: some View {
        Text(syncTimeText)
            .font(.themeCaption)
            .foregroundStyle(Color.themeTertiaryText)
    }

    private var goalProgressBar: some View {
        ProgressTrack(progress: model.goalProgress, height: 8, minimumFillWidth: 6)
    }

    private var goalRemainingValue: String {
        if model.isLoading || !model.todayDataFresh { return "—" }
        let remaining = model.dailyStepGoal - model.todaySteps
        return remaining > 0 ? "还差 \(Formatters.steps(remaining)) 步" : "已达标 🎉"
    }

    private var displayTodaySteps: String {
        guard !model.isLoading, model.todayDataFresh else { return "—" }
        return Formatters.steps(model.todaySteps)
    }

    private var secondaryMetricsText: String {
        guard !model.isLoading else { return "正在读取「健康」数据…" }
        guard model.todayDataFresh else { return "健康数据还没更新，下拉刷新试试" }
        return "\(Formatters.kilometers(model.todayDistance)) km · \(Int(model.main.activity.todayCalories)) kcal · \(model.main.activity.todayActiveMinutes) 分钟"
    }

    private var syncTimeText: String {
        guard model.todayDataFresh, let lastSyncAt = model.lastSyncAt else { return "尚未同步" }
        return "\(lastSyncAt.formatted(date: .omitted, time: .shortened)) 同步"
    }
}
