//
//  WidgetCommonViews.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：组件视图的通用零件（进度条、达成环、双标记位置条、标题行、空态与降级态）。
//  依赖：SwiftUI、WidgetTheme、WidgetSnapshot。
//  被谁使用：StepJoyWidgetShared/WidgetViews 下的全部组件视图。
//
//  约定：这里的视图只接收快照值类型，不 import SwiftData / Route，
//  因此同一份代码既能编进组件扩展，也能编进 App（App 侧用于 DEBUG 视觉验收）。
//

import SwiftUI

// MARK: - 进度条

/// 组件内的进度条：进度为 0 时不画色块，一旦有进度就至少留一个小圆头，
/// 避免"看着像没数据"（与 App 内 ProgressTrack 的处理一致）。
struct WidgetProgressBar: View {
    let fraction: Double
    var tint: Color = WidgetTheme.accent
    var height: CGFloat = 7
    /// 是否保留最小填充（首页进度条保留，段内细进度条也保留）。
    var keepsMinimumFill: Bool = true

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(WidgetTheme.track)
                Capsule().fill(tint).frame(width: fillWidth(in: geo.size.width))
            }
        }
        .frame(height: height)
    }

    private func fillWidth(in width: CGFloat) -> CGFloat {
        let value = min(max(fraction, 0), 1)
        let raw = width * value
        guard value > 0, keepsMinimumFill else { return raw }
        return max(raw, height)
    }
}

// MARK: - 达成环

/// 目标达成环：外环为进度，环心放调用方给的内容（步数 / 达成率）。
struct WidgetStepsRing<Content: View>: View {
    let progress: Double
    var tint: Color = WidgetTheme.accent
    var size: CGFloat = 84
    var lineWidth: CGFloat = 9
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Circle()
                .stroke(WidgetTheme.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            content()
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 双标记位置条

/// 你与伙伴在线路上的相对位置：底轨 + 差距高亮段 + 两个标记点。
/// 差距用"两个点之间的距离"表达，颜色只是辅助（锁屏单色下依然可读）。
struct WidgetDualRail: View {
    /// 你在整条线路上的位置比例（0...1）。
    let userFraction: Double
    /// 伙伴在整条线路上的位置比例（0...1）。
    let companionFraction: Double
    var height: CGFloat = 18

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let userX = width * clamp(userFraction)
            let companionX = width * clamp(companionFraction)
            let left = min(userX, companionX)
            let right = max(userX, companionX)

            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(WidgetTheme.track)
                    .frame(width: width, height: 5)
                    .offset(y: (height - 5) / 2)
                Capsule()
                    .fill(WidgetTheme.accent.opacity(0.5))
                    .frame(width: max(right - left, 0), height: 5)
                    .offset(x: left, y: (height - 5) / 2)
                marker(color: WidgetTheme.accent)
                    .offset(x: userX - 7, y: (height - 14) / 2)
                marker(color: WidgetTheme.companion)
                    .offset(x: companionX - 7, y: (height - 14) / 2)
            }
        }
        .frame(height: height)
    }

    private func marker(color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 14, height: 14)
            .overlay(Circle().stroke(Color.white, lineWidth: 2.5))
    }

    private func clamp(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }
}

// MARK: - 标题与脚注

/// 组件顶部的标题行：左侧标题、右侧可选信息（同步时间 / emoji）。
struct WidgetHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: WidgetFont.body, weight: .semibold))
                .foregroundStyle(WidgetTheme.inkSoft)
                .lineLimit(1)
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing)
                    .font(.system(size: WidgetFont.caption))
                    .foregroundStyle(WidgetTheme.inkFaint)
                    .lineLimit(1)
            }
        }
    }
}

/// 快照陈旧提示：超过 24 小时没更新时，在角落标一句实话，
/// 而不是让用户以为组件显示的是实时数据。
struct WidgetStaleNote: View {
    let snapshot: WidgetSnapshot
    let now: Date

    var body: some View {
        if snapshot.isStale(at: now) {
            Text("上次同步 \(WidgetFormat.syncText(snapshot.generatedAt, now: now))")
                .font(.system(size: WidgetFont.caption))
                .foregroundStyle(WidgetTheme.inkFaint)
                .lineLimit(1)
        }
    }
}

// MARK: - 空态与降级态

/// 组件通用空态：一句话 + 一个明确的下一步动作。
struct WidgetEmptyView: View {
    let symbol: String
    let title: String
    var detail: String? = nil

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(WidgetTheme.accent)
            Text(title)
                .font(.system(size: WidgetFont.title, weight: .semibold))
                .foregroundStyle(WidgetTheme.ink)
                .multilineTextAlignment(.center)
            if let detail {
                Text(detail)
                    .font(.system(size: WidgetFont.footnote))
                    .foregroundStyle(WidgetTheme.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 未授权健康数据：所有组件共用的降级态（点击进 App 完成授权）。
struct WidgetUnauthorizedView: View {
    var body: some View {
        WidgetEmptyView(
            symbol: "heart.text.square",
            title: "点这里开启健康数据",
            detail: "步数与距离来自「健康」App，授权后即可看到进度"
        )
    }
}

/// 还没有任何快照（首次安装、尚未打开过 App）。
struct WidgetNoSnapshotView: View {
    var body: some View {
        WidgetEmptyView(
            symbol: "figure.walk",
            title: "打开步里同步一次",
            detail: "组件显示的是最近一次同步的结果"
        )
    }
}

/// 没有选中线路。
struct WidgetNoRouteView: View {
    var body: some View {
        WidgetEmptyView(
            symbol: "map",
            title: "选一条线路开始云旅行",
            detail: "在 App 里挑一条心仪的线路"
        )
    }
}

/// 没有启用伙伴。
struct WidgetNoCompanionView: View {
    var body: some View {
        WidgetEmptyView(
            symbol: "pawprint",
            title: "挑个伙伴陪你走",
            detail: "它会和你走同一条线路，还会写旅行日记"
        )
    }
}

// MARK: - 格式化

/// 组件内的展示格式（时间文案；数值格式化统一用 Formatters，保证与 App 口径一致）。
enum WidgetFormat {
    /// 同步时间：「今天 20:14」/「昨天 20:14」/「9月25日 20:14」。
    static func syncText(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let time = date.formatted(.dateTime.hour().minute())
        if calendar.isDate(date, inSameDayAs: now) { return "今天 \(time)" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return "昨天 \(time)"
        }
        let day = date.formatted(.dateTime.month().day())
        return "\(day) \(time)"
    }

    /// 星期标签（近 7 天柱状图）。
    static func weekday(_ date: Date, calendar: Calendar = .current) -> String {
        let labels = ["日", "一", "二", "三", "四", "五", "六"]
        let index = calendar.component(.weekday, from: date) - 1
        guard labels.indices.contains(index) else { return "" }
        return labels[index]
    }
}
