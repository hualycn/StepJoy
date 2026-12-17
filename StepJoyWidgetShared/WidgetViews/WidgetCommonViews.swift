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
///
/// 右侧这一格宽度有限（小尺寸内部只有约 126pt，标题就占掉约 48pt），因此：
/// - 调用方必须用 `WidgetFormat.lastSyncShortText` 这类**长度可控**的短文案，不要塞整句话；
/// - 这里再留一层兜底 `minimumScaleFactor`，遇到 12 小时制等更长的地域写法时缩小而不是截断。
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
                    .minimumScaleFactor(0.7)
            }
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
///
/// 时间文案分两档，长度都是**可控的**（组件头部/底部各只有一行，超宽会被截断）：
/// - `lastSyncShortText`：头部那一格专用，最长 "昨天 22:30"（约 51pt @10pt）；
/// - `lastSyncText`：正文里的完整说法，最长 "上次同步 昨天 22:30"（约 104pt @11pt）。
enum WidgetFormat {
    /// 头部/角落用的极短同步标记。
    ///
    /// 今天 = "20:14"、昨天 = "昨天 22:30"、更早 = "9月27日"（不再带时刻：
    /// 小尺寸头部只剩约 70pt 给这一格，"9月27日 22:30" 在 12 小时制地域会写到 90pt 以上，会把标题挤掉）。
    static func lastSyncShortText(
        _ date: Date?,
        now: Date = .now,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String {
        guard let date else { return "待同步" }
        if calendar.isDate(date, inSameDayAs: now) { return clockText(date, calendar: calendar) }
        if isYesterday(date, now: now, calendar: calendar) {
            return "昨天 \(clockText(date, calendar: calendar))"
        }
        return date.formatted(monthDayStyle(calendar: calendar, locale: locale))
    }

    /// 正文里的完整说法（"上次同步 …"）：小尺寸底部一行、中尺寸指标行、锁屏矩形第二行用它。
    ///
    /// 今天 = "上次同步 今天 20:14"（App 今天同步过、但当时还没读到今天的健康数据）、
    /// 昨天 = "上次同步 昨天 22:30"、更早 = "上次同步 9月27日"。
    static func lastSyncText(
        _ date: Date?,
        now: Date = .now,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String {
        guard let date else { return "待同步" }
        if calendar.isDate(date, inSameDayAs: now) {
            return "上次同步 今天 \(clockText(date, calendar: calendar))"
        }
        return "上次同步 \(lastSyncShortText(date, now: now, calendar: calendar, locale: locale))"
    }

    /// 星期标签（近 7 天柱状图）。
    static func weekday(_ date: Date, calendar: Calendar = .current) -> String {
        let labels = ["日", "一", "二", "三", "四", "五", "六"]
        let index = calendar.component(.weekday, from: date) - 1
        guard labels.indices.contains(index) else { return "" }
        return labels[index]
    }

    // MARK: - 私有

    /// 固定 24 小时制 "22:30"（宽度恒为 5 个字符）。
    ///
    /// 为什么不用 `date.formatted(.dateTime.hour().minute())`：
    /// 12 小时制的地域会写成 "晚上10:30" / "10:30 PM"，组件头部那一格放不下；
    /// 而用 `amPM: .omitted` 省略后又会退化成 "10:30"，把 22:30 说成 10:30（歧义）。
    /// 组件里的时间戳只需要"什么时候同步的"，固定 24 小时制最稳、也最短。
    private static func clockText(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    /// "9月27日" / "Sep 27"（跟随地域，宽度都在 40pt @10pt 上下）。
    private static func monthDayStyle(calendar: Calendar, locale: Locale) -> Date.FormatStyle {
        Date.FormatStyle(
            date: .omitted,
            time: .omitted,
            locale: locale,
            calendar: calendar,
            timeZone: calendar.timeZone
        )
        .month()
        .day()
    }

    private static func isYesterday(_ date: Date, now: Date, calendar: Calendar) -> Bool {
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: now) else { return false }
        return calendar.isDate(date, inSameDayAs: yesterday)
    }
}
