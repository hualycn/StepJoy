// 首页布局、提示与操作入口。
// 依赖 SwiftUI 和当前页面的展示数据。
// 由上层页面提供数据与操作。

import SwiftUI

struct HomeTab: View {
    let model: HomeViewModel
    let onOpenMenu: () -> Void
    let onOpenRoutePicker: () -> Void
    let onRefresh: () async -> Void
    let onRequestAuthorization: () -> Void
    let onOpenSettings: () -> Void
    let onPlan: (MorningPlan?) -> Void

    // 单栏变双栏时，活动卡片会移动到另一个滚动区。
    @State private var weeklyMetric: WeeklyMetric = .steps
    @State private var planExpanded: Bool?

    var body: some View {
        NavigationStack {
            AdaptivePage(bottomPadding: 28) {
                greeting
                if AppDiagnostics.isStorageDegraded { storageDegradedCard }
                if model.main.needsHealthGuidance { authorizationCard }
                if let errorMessage = model.main.errorMessage, !model.main.needsHealthGuidance { errorCard(errorMessage) }
                HomeJourneyCard(model: model, onOpenRoutePicker: onOpenRoutePicker)
                TodayActivityCard(model: model, onOpenSettings: onOpenSettings)
                    .pageColumn(.secondary)
                if let state = model.main.state {
                    MorningPlanCard(state: state, choose: onPlan, expanded: $planExpanded)
                        .pageColumn(.secondary)
                }
                JourneyLandscape()
                WeeklyTrendCard(
                    weeklyData: model.main.activity.weeklyData,
                    dailyStepGoal: model.dailyStepGoal,
                    isLoading: model.isLoading,
                    weeklyMetric: $weeklyMetric
                )
                .pageColumn(.secondary)
            }
            .refreshable { await onRefresh() }
            .background(Color.themeBackground)
            .navigationTitle("首页")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .pagePinnedAction) {
                    Button("打开菜单", systemImage: "ellipsis", action: onOpenMenu)
                        .labelStyle(.iconOnly)
                }
            }
        }
    }

    private var greeting: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(model.greeting).font(.themeBody).foregroundStyle(.secondary)
            Text(model.greetingHeadline)
                .font(.themePageTitle)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    private var authorizationCard: some View {
        infoCard(
            icon: "heart.text.square",
            title: "还没读到健康数据",
            message: "步数与距离来自「健康」App。若系统没再弹窗，请到 设置 → 隐私与安全性 → 健康 → 步里，打开「步数」与「步行 + 跑步距离」，再回到首页下拉刷新。",
            actionTitle: "去授权",
            action: onRequestAuthorization
        )
    }

    private var storageDegradedCard: some View {
        infoCard(
            icon: "externaldrive.badge.exclamationmark",
            title: "本地数据暂时无法读取",
            message: "App 已进入临时模式：本次的进度与设置不会被保存。建议重启 App；若仍如此，请通过「反馈与联系」告诉我们。",
            actionTitle: nil,
            action: {}
        )
    }

    private func infoCard(
        icon: String,
        title: String,
        message: String,
        actionTitle: String?,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(Color.themeAccentText)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.themeBody.weight(.semibold))
                Text(message)
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if let actionTitle {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.themeFootnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.themeAccentFill)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }

    private func errorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 20))
                .foregroundStyle(Color.themeAccentText)
            VStack(alignment: .leading, spacing: 4) {
                Text("数据读取失败")
                    .font(.themeBody.weight(.semibold))
                Text(message)
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button {
                Task { await onRefresh() }
            } label: {
                Text("重试")
                    .font(.themeFootnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.themeAccentFill)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }


}
