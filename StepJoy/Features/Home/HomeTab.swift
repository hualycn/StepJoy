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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    if AppDiagnostics.isStorageDegraded { storageDegradedCard }
                    if model.main.needsHealthGuidance { authorizationCard }
                    if let errorMessage = model.main.errorMessage, !model.main.needsHealthGuidance { errorCard(errorMessage) }
                    HomeJourneyCard(model: model, onOpenRoutePicker: onOpenRoutePicker)
                    TodayActivityCard(model: model, onOpenSettings: onOpenSettings)
                    WeeklyTrendCard(
                        weeklyData: model.main.activity.weeklyData,
                        dailyStepGoal: model.dailyStepGoal,
                        isLoading: model.isLoading
                    )
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .refreshable { await onRefresh() }
            .background(Color.themeBackground)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.greeting).font(.themeBody).foregroundStyle(.secondary)
                Text(model.greetingHeadline)
                    .font(.themePageTitle)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(action: onOpenMenu) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 40, height: 40)
                    .background(Color.themeCard)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.05), radius: 4, y: 2)
            }
            .accessibilityLabel("打开菜单")
        }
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
