//
//  TodayStepsViews.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：「今日步数」组件的各个 family 视图（小 / 中 / 锁屏圆 / 锁屏矩形 / 锁屏行内）。
//  依赖：SwiftUI、WidgetTheme、WidgetSnapshot、WidgetCommonViews。
//  被谁使用：TodayStepsWidget（组件扩展）、App 的 DEBUG 组件预览页。
//
//  设计口径（见 docs/桌面组件功能方案.md 4.1）：这是习惯闭环组件，
//  只回答"今天走了多少、离目标还差多少"，不掺线路与伙伴信息。
//

import SwiftUI

// MARK: - 小尺寸

struct TodayStepsSmallView: View {
    let snapshot: WidgetSnapshot
    let context: WidgetRenderContext
    let now: Date

    var body: some View {
        if !snapshot.isAuthorized {
            WidgetUnauthorizedView()
        } else {
            content
        }
    }

    /// 今天的数据可不可信。false 时（跨天刚归零，或今天还没读到健康数据）不能显示 0——
    /// 那个 0 是占位，会被读成"今天确实一步没走"。
    private var hasTodayData: Bool { snapshot.hasTodayData(for: now) }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 头部只放长度可控的短标记（今天"20:14" / 昨天"昨天 22:30" / 更早"9月27日"），
            // 完整说法「上次同步 …」放在底部那一行，避免把标题挤掉。
            WidgetHeader(
                title: "今日步数",
                trailing: WidgetFormat.lastSyncShortText(snapshot.healthReadAt, now: now)
            )
            Spacer(minLength: 2)
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                stepsRing
                Spacer(minLength: 0)
            }
            Spacer(minLength: 2)
            Text(footText)
                .font(.system(size: WidgetFont.footnote, weight: .semibold))
                .foregroundStyle(footColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var stepsRing: some View {
        WidgetStepsRing(
            progress: hasTodayData ? snapshot.today.progress : 0,
            tint: hasTodayData && snapshot.today.isGoalReached ? WidgetTheme.leadGreen : WidgetTheme.accent,
            size: 84,
            lineWidth: 9
        ) {
            VStack(spacing: 0) {
                Text(hasTodayData ? Formatters.steps(snapshot.today.steps) : "—")
                    .font(.system(size: 18, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(WidgetTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("步")
                    .font(.system(size: WidgetFont.caption))
                    .foregroundStyle(WidgetTheme.inkSoft)
            }
        }
    }

    private var footText: String {
        // 还没同步今天的数据：这一行就说清楚"什么时候同步过"，而不是催用户走（见 docs 第八章）。
        guard hasTodayData else { return WidgetFormat.lastSyncText(snapshot.healthReadAt, now: now) }
        if snapshot.today.isGoalReached { return "已达标 🎉" }
        if snapshot.today.steps == 0 { return "今天也走一走吧" }
        if context.isEvening { return "今天走到这里，很好" }
        return "还差 \(Formatters.steps(snapshot.today.remainingSteps)) 步"
    }

    private var footColor: Color {
        guard hasTodayData else { return WidgetTheme.inkFaint }
        return snapshot.today.isGoalReached ? WidgetTheme.leadGreen : WidgetTheme.inkSoft
    }
}

// MARK: - 中尺寸

struct TodayStepsMediumView: View {
    let snapshot: WidgetSnapshot
    let context: WidgetRenderContext
    let now: Date

    var body: some View {
        if !snapshot.isAuthorized {
            WidgetUnauthorizedView()
        } else {
            content
        }
    }

    /// 今天的数据可不可信（口径见 `TodayStepsSmallView.hasTodayData`）。
    private var hasTodayData: Bool { snapshot.hasTodayData(for: now) }

    private var isGoalReached: Bool { hasTodayData && snapshot.today.isGoalReached }

    private var content: some View {
        HStack(spacing: 16) {
            WidgetStepsRing(
                progress: hasTodayData ? snapshot.today.progress : 0,
                tint: isGoalReached ? WidgetTheme.leadGreen : WidgetTheme.accent,
                size: 96,
                lineWidth: 10
            ) {
                VStack(spacing: 0) {
                    Text(hasTodayData ? "\(snapshot.today.percentText)%" : "—")
                        .font(.system(size: 20, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(isGoalReached ? WidgetTheme.leadGreen : WidgetTheme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("达成率")
                        .font(.system(size: WidgetFont.caption))
                        .foregroundStyle(WidgetTheme.inkSoft)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                WidgetHeader(
                    title: "今日步数 · 目标 \(Formatters.steps(snapshot.today.goal))",
                    trailing: WidgetFormat.lastSyncShortText(snapshot.healthReadAt, now: now)
                )

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(hasTodayData ? Formatters.steps(snapshot.today.steps) : "—")
                        .font(.system(size: 28, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(WidgetTheme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("步")
                        .font(.system(size: WidgetFont.footnote))
                        .foregroundStyle(WidgetTheme.inkSoft)
                    Spacer(minLength: 4)
                    Text(statusText)
                        .font(.system(size: WidgetFont.body, weight: .bold))
                        .foregroundStyle(isGoalReached ? WidgetTheme.leadGreen : WidgetTheme.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                WidgetProgressBar(
                    fraction: hasTodayData ? snapshot.today.progress : 0,
                    tint: isGoalReached ? WidgetTheme.leadGreen : WidgetTheme.accent
                )

                Text(metricsText)
                    .font(.system(size: WidgetFont.footnote))
                    .foregroundStyle(WidgetTheme.inkSoft)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Text(noteText)
                    .font(.system(size: WidgetFont.caption))
                    .foregroundStyle(WidgetTheme.inkFaint)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var statusText: String {
        guard hasTodayData else { return "还没同步" }
        if snapshot.today.isGoalReached { return "已达标 🎉" }
        if snapshot.today.steps == 0 { return "走一走吧" }
        if context.isEvening { return "今天走到这里" }
        return "还差 \(Formatters.steps(snapshot.today.remainingSteps))"
    }

    /// 没同步到今天的步数时，指标行改成"上次同步 …"：距离/消耗都是按步数估的，没有步数就没有它们。
    private var metricsText: String {
        guard hasTodayData else { return WidgetFormat.lastSyncText(snapshot.healthReadAt, now: now) }
        return "\(Formatters.kilometers(snapshot.today.distanceM)) km · \(Int(snapshot.today.kcal.rounded())) kcal · \(snapshot.today.activeMinutes) 分钟"
    }

    /// 跑步机 / 室内走动没有「步行+跑步距离」记录：就地说清楚，避免用户以为线路坏了。
    private var noteText: String {
        guard hasTodayData else { return "打开步里同步今天的步数" }
        if snapshot.today.steps > 0, snapshot.today.distanceM < 1 {
            return "今天的步数没有对应的步行距离，线路暂时不会前进"
        }
        return "距离来自「健康」，消耗与时长按步数估算"
    }
}

// MARK: - 锁屏

/// 锁屏圆形：达成率环（默认）+ 步数或百分比。
struct TodayStepsAccessoryCircularView: View {
    let snapshot: WidgetSnapshot
    let context: WidgetRenderContext
    let now: Date

    var body: some View {
        if !snapshot.isAuthorized {
            Image(systemName: "heart.text.square")
                .font(.system(size: 20))
        } else {
            ZStack {
                Circle()
                    .stroke(.secondary.opacity(0.35), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: hasTodayData ? snapshot.today.progress : 0)
                    .stroke(.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(centerText)
                    .font(.system(size: 12, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 2)
            }
            .frame(width: 54, height: 54)
        }
    }

    private var hasTodayData: Bool { snapshot.hasTodayData(for: now) }

    private var centerText: String {
        guard hasTodayData else { return "—" }
        return context.hideLockScreenSteps
            ? "\(snapshot.today.percentText)%"
            : Formatters.steps(snapshot.today.steps)
    }
}

/// 锁屏矩形：步数 + 目标进度 + 还差多少。
struct TodayStepsAccessoryRectangularView: View {
    let snapshot: WidgetSnapshot
    let context: WidgetRenderContext
    let now: Date

    var body: some View {
        if !snapshot.isAuthorized {
            Text("点按开启健康数据")
                .font(.system(size: 13, weight: .semibold))
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(titleText)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                WidgetProgressBar(fraction: hasTodayData ? snapshot.today.progress : 0, tint: .primary, height: 4)
                Text(detailText)
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var hasTodayData: Bool { snapshot.hasTodayData(for: now) }

    /// 关闭"锁屏显示具体步数"后，只给目标达成率与状态词。
    private var titleText: String {
        guard hasTodayData else { return "今日步数待同步" }
        if context.hideLockScreenSteps {
            return snapshot.today.isGoalReached
                ? "今日目标 · 已达标"
                : "今日目标 · \(snapshot.today.percentText)%"
        }
        return "\(Formatters.steps(snapshot.today.steps)) / \(Formatters.steps(snapshot.today.goal)) 步"
    }

    private var detailText: String {
        guard hasTodayData else { return WidgetFormat.lastSyncText(snapshot.healthReadAt, now: now) }
        if snapshot.today.isGoalReached { return "已达标 🎉 · \(Formatters.kilometers(snapshot.today.distanceM)) km" }
        if context.hideLockScreenSteps { return "还差 \(snapshot.today.remainingPercentText)% 到目标" }
        return "还差 \(Formatters.steps(snapshot.today.remainingSteps)) 步 · \(Formatters.kilometers(snapshot.today.distanceM)) km"
    }
}

/// 锁屏行内（时间上方一行）。
struct TodayStepsAccessoryInlineView: View {
    let snapshot: WidgetSnapshot
    let context: WidgetRenderContext
    let now: Date

    var body: some View {
        Text(text)
    }

    private var text: String {
        guard snapshot.isAuthorized else { return "步里 · 点按开启健康数据" }
        guard snapshot.hasTodayData(for: now) else { return "今日步数待同步" }
        if context.hideLockScreenSteps {
            return snapshot.today.isGoalReached ? "今日目标已达标 🎉" : "今日目标 \(snapshot.today.percentText)%"
        }
        if snapshot.today.isGoalReached {
            return "今日 \(Formatters.steps(snapshot.today.steps)) 步 · 已达标 🎉"
        }
        return "今日 \(Formatters.steps(snapshot.today.steps)) 步 · 还差 \(Formatters.steps(snapshot.today.remainingSteps))"
    }
}
