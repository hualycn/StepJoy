//
//  JourneyViews.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：「在路上」组件的各个 family 视图（中 / 大 / 锁屏矩形 / 锁屏行内）。
//  依赖：SwiftUI、WidgetTheme、WidgetSnapshot、WidgetCommonViews。
//  被谁使用：JourneyWidget（组件扩展）、App 的 DEBUG 组件预览页。
//
//  设计口径（见 docs/桌面组件功能方案.md 4.2）：这是步里的门面组件，
//  回答"我在哪条线路的哪一段、距下一站多远"。中尺寸讲透当前路段，
//  大尺寸才摊开节点时间线与今日小结。
//

import SwiftUI

// MARK: - 中尺寸

struct JourneyMediumView: View {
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
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(journey.routeEmoji)
                    .font(.system(size: 16))
                Text(journey.routeName)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(WidgetTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text(percentText(journey))
                    .font(.system(size: 16, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(WidgetTheme.accentText)
            }

            WidgetProgressBar(fraction: journey.percent)

            HStack(spacing: 6) {
                Text("已走 \(Formatters.kilometers(journey.doneM)) / \(Formatters.kilometers(journey.totalM)) km")
                Spacer(minLength: 4)
                Text("距终点 \(Formatters.kilometers(max(journey.remainingToEndM, 0))) km")
            }
            .font(.system(size: WidgetFont.footnote))
            .foregroundStyle(WidgetTheme.inkSoft)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)

            WidgetSegmentBox(journey: journey)
        }
    }
}

// MARK: - 大尺寸

struct JourneyLargeView: View {
    let snapshot: WidgetSnapshot
    let now: Date

    /// 底部今日小结（与今日步数组件同一口径）。
    private var todaySummaryText: String {
        guard snapshot.hasTodayData(for: now) else {
            return "今日待同步 · \(WidgetFormat.lastSyncText(snapshot.healthReadAt, now: now))"
        }
        return "今日 \(Formatters.steps(snapshot.today.steps)) 步 · \(Formatters.kilometers(snapshot.today.distanceM)) km"
    }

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
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Text(journey.routeEmoji)
                    .font(.system(size: 18))
                Text(journey.routeName)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(WidgetTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text("切换 ›")
                    .font(.system(size: WidgetFont.footnote, weight: .semibold))
                    .foregroundStyle(WidgetTheme.accentText)
            }

            HStack(alignment: .lastTextBaseline, spacing: 10) {
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    Text("\(Formatters.percentText(journey.percent * 100))")
                        .font(.system(size: WidgetFont.metricHuge, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(WidgetTheme.accentText)
                    Text("%")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(WidgetTheme.accentText)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("已走 \(Formatters.kilometers(journey.doneM)) km / \(Formatters.kilometers(journey.totalM)) km")
                    Text("距终点 \(Formatters.kilometers(max(journey.remainingToEndM, 0))) km · 已点亮 \(journey.litNodes)/\(journey.totalNodes) 个节点")
                }
                .font(.system(size: WidgetFont.footnote))
                .foregroundStyle(WidgetTheme.inkSoft)
                .monospacedDigit()
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            }

            WidgetProgressBar(fraction: journey.percent)

            WidgetSegmentBox(journey: journey)

            WidgetNodeTimeline(journey: journey)

            Divider().overlay(WidgetTheme.track)

            HStack(spacing: 6) {
                // 今日小结与今日步数组件同一口径：今天还没同步到健康数据时不给数字
                // （归零后的 0 会被读成"今天一步没走"），只说明状态。
                Text(todaySummaryText)
                    .font(.system(size: WidgetFont.footnote))
                    .foregroundStyle(WidgetTheme.inkSoft)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if let companion = snapshot.companion {
                    Text("\(companion.emoji) \(companion.gapText)")
                        .font(.system(size: WidgetFont.footnote, weight: .semibold))
                        .foregroundStyle(WidgetTheme.accentText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }
}

// MARK: - 共用零件

/// 当前路段框：上一站 → 下一站 + 段内进度 + 还剩多远。
struct WidgetSegmentBox: View {
    let journey: JourneySnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let from = journey.fromNode, let to = journey.toNode {
                HStack(spacing: 5) {
                    Text("\(journey.fromEmoji ?? "") \(from)")
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(WidgetTheme.accent)
                    Text("\(journey.toEmoji ?? "") \(to)")
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(WidgetTheme.ink)

                WidgetProgressBar(fraction: journey.segmentProgress, height: 5)

                Text(restText)
                    .font(.system(size: WidgetFont.caption, weight: .semibold))
                    .foregroundStyle(WidgetTheme.accentText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                Text("这段路的节点还在准备中")
                    .font(.system(size: WidgetFont.footnote))
                    .foregroundStyle(WidgetTheme.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(WidgetTheme.warm)
        .clipShape(RoundedRectangle(cornerRadius: WidgetTheme.Radius.inner))
    }

    private var restText: String {
        if journey.isFinished { return "已经抵达终点 🏁" }
        return "这一段还剩 \(Formatters.distance(journey.remainingToNextM)) · 预计还需 \(journey.estimatedFinishText)"
    }
}

/// 三个关键节点的迷你时间线：上一站 / 正在这一段 / 下一站。
/// 组件不能滚动，完整节点列表只会变成一堵墙，所以只画这三个点。
struct WidgetNodeTimeline: View {
    let journey: JourneySnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row(
                dotColor: WidgetTheme.leadGreen,
                filled: true,
                title: journey.fromNode.map { "\(journey.fromEmoji ?? "") \($0)" } ?? "起点",
                trailing: "已抵达"
            )
            connector
            row(
                dotColor: WidgetTheme.accent,
                filled: true,
                title: "正在这段路上",
                trailing: journey.isFinished ? "已走完" : "还剩 \(Formatters.distance(journey.remainingToNextM))",
                emphasized: true
            )
            connector
            row(
                dotColor: WidgetTheme.track,
                filled: true,
                title: journey.toNode.map { "\(journey.toEmoji ?? "") \($0)" } ?? "终点",
                trailing: "下一站"
            )
        }
    }

    private var connector: some View {
        Rectangle()
            .fill(WidgetTheme.track)
            .frame(width: 2, height: 10)
            .padding(.leading, 4)
    }

    private func row(
        dotColor: Color,
        filled: Bool,
        title: String,
        trailing: String,
        emphasized: Bool = false
    ) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(dotColor)
                .frame(width: 10, height: 10)
            Text(title)
                .font(.system(size: WidgetFont.footnote, weight: emphasized ? .bold : .regular))
                .foregroundStyle(emphasized ? WidgetTheme.ink : WidgetTheme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 4)
            Text(trailing)
                .font(.system(size: WidgetFont.caption))
                .foregroundStyle(WidgetTheme.inkFaint)
                .monospacedDigit()
                .lineLimit(1)
        }
    }
}

// MARK: - 锁屏

/// 锁屏矩形：线路名 + 完成度 + 距下一站。
struct JourneyAccessoryRectangularView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        if !snapshot.isAuthorized {
            Text("点按开启健康数据")
                .font(.system(size: 13, weight: .semibold))
        } else if let journey = snapshot.journey {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(journey.routeEmoji) \(journey.routeName) · \(percentText(journey))")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                WidgetProgressBar(fraction: journey.percent, tint: .primary, height: 4)
                Text(detailText(journey))
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text("选一条线路开始云旅行")
                .font(.system(size: 13, weight: .semibold))
        }
    }

    private func detailText(_ journey: JourneySnapshot) -> String {
        if journey.isFinished { return "已走完全程 🏁" }
        guard let to = journey.toNode else {
            return "已走 \(Formatters.kilometers(journey.doneM)) km"
        }
        return "距 \(to) \(Formatters.distance(journey.remainingToNextM))"
    }
}

/// 锁屏行内。
struct JourneyAccessoryInlineView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        Text(text)
    }

    private var text: String {
        guard snapshot.isAuthorized else { return "步里 · 点按开启健康数据" }
        guard let journey = snapshot.journey else { return "步里 · 还没有选择线路" }
        if journey.isFinished { return "\(journey.routeName) 已走完全程 🏁" }
        guard let to = journey.toNode else {
            return "\(journey.routeName) \(percentText(journey))"
        }
        return "\(journey.routeName) \(percentText(journey)) · 距\(to) \(Formatters.distance(journey.remainingToNextM))"
    }
}

// MARK: - 工具

private func percentText(_ journey: JourneySnapshot) -> String {
    "\(Formatters.percentText(journey.percent * 100))%"
}
