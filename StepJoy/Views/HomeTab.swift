//
//  HomeTab.swift
//  StepJoy
//
//  职责：首页 Tab（「旅程优先」版式）：旅程卡 → 今日步数 → 近 7 天。
//       首屏主角是"我走到哪了"：旅程卡用内外双环当唯一的大图形（外环你、内环伙伴，环心是你的完成度），
//       右侧三个带彩色图标的数据块
//       给出已点亮节点 / 距终点 / 伙伴差距；下方仍是"当前路段"路径（JourneyRail）与伙伴台词，
//       这样进度为 0 的第一天也有内容可看。
//       顶部标题只讲状态，不重复线路名——线路信息集中在主卡里，顶部不再出现第二处线路文字。
//       今日步数压成一张紧凑卡：主数字是步数而不是百分比，目标未达成时只说还差多少步。
//       所有数据由 RootTabView 传入，无模拟数据。
//  依赖：ProgressRing、JourneyRail、CompanionDialogueBubble、CompanionMoodEngine、Formatters。
//  被谁使用：RootTabView。
//

import SwiftUI

struct HomeTab: View {
    let route: Route?
    /// 当前路段（上一个已到达节点 → 下一个目标节点）；无线路或节点不足时为 nil
    let segment: SegmentDisplayItem?
    let companion: Companion?
    let dailyStepGoal: Int
    let todaySteps: Int
    let todayDistance: Double
    let todayCalories: Double
    let todayActiveMinutes: Int
    let userTotalDistance: Double
    /// 当前线路的全部节点（含状态）：用于主卡的"已点亮 n/m 节点"，口径与线路页一致
    let nodes: [NodeDisplayItem]
    let weeklyData: [DailyStepRecord]
    let companionDistance: Double
    let onOpenMenu: () -> Void
    let onOpenRoutePicker: () -> Void
    /// 下拉刷新：重新同步健康数据
    let onRefresh: () async -> Void
    /// 健康数据未授权（被拒或不可用）时展示降级提示卡片
    let authorizationDenied: Bool
    /// 首次加载中（健康数据尚未返回）：展示占位而不是直接显示 0
    let isLoading: Bool
    /// 最近一次成功同步时间（nil 表示尚未同步）
    let lastSyncAt: Date?
    /// 读取/同步失败时的提示文案（nil 表示无错误）
    let errorMessage: String?
    /// 重新申请健康数据授权：系统无法再弹窗时应引导用户前往系统设置
    let onRequestAuthorization: () -> Void
    let onOpenSettings: () -> Void

    private let dialogueEngine = CompanionDialogueEngine()
    private let moodEngine = CompanionMoodEngine()

    /// 今日活动能量（从 HealthKit 读取）。
    private var displayCalories: Int { Int(todayCalories) }
    /// 今日锻炼分钟（从 HealthKit 读取）。
    private var displayActiveMinutes: Int { todayActiveMinutes }

    /// 问候语随当日时间变化。
    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: .now)
        switch hour {
        case 5..<12: return "早上好"
        case 12..<18: return "下午好"
        default: return "晚上好"
        }
    }

    /// 首屏标题：只讲状态，不再重复线路名（线路名只在下方主卡里出现一次）。
    private var greetingHeadline: String {
        if goalReached {
            return "今日目标已达成，走得很漂亮"
        }
        if todaySteps == 0 {
            return "今天也走一走吧"
        }
        return "继续保持，你在路上"
    }

    private var goalProgress: Double {
        guard dailyStepGoal > 0 else { return 0 }
        return min(Double(todaySteps) / Double(dailyStepGoal), 1.0)
    }

    private var goalReached: Bool {
        dailyStepGoal > 0 && todaySteps >= dailyStepGoal
    }

    private var companionMood: CompanionMood {
        moodEngine.calculateMood(userDistance: userTotalDistance, companionDistance: companionDistance)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    if authorizationDenied { authorizationCard }
                    if let errorMessage { errorCard(errorMessage) }
                    if let route = route {
                        journeyCard(route)
                    } else {
                        emptyRouteCard
                    }
                    todayStepsCard
                    weeklyTrendCard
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
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(greeting).font(.themeBody).foregroundStyle(.secondary)
                Text(greetingHeadline).font(.themePageTitle)
            }
            Spacer()
            Button(action: onOpenMenu) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 40, height: 40)
                    .background(Color.themeCard)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.05), radius: 4, y: 2)
            }
        }
        .padding(.top, 8)
    }

    /// 健康数据不可用时的降级卡片：给出明确的授权入口，避免首页静默显示 0。
    private var authorizationCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "heart.text.square")
                .font(.system(size: 20))
                .foregroundStyle(Color.themeAccentText)
            VStack(alignment: .leading, spacing: 4) {
                Text("还没读到健康数据")
                    .font(.themeBody.weight(.semibold))
                Text("步数与距离来自「健康」App，授权后即可看到今日进度。")
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(action: onRequestAuthorization) {
                Text("去授权")
                    .font(.themeFootnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.themeAccentText)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }

    /// 同步失败卡片：给出可执行的重试入口，而不是静默失败。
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
                    .background(Color.themeAccentText)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }

    // MARK: - 当前路段（首屏主角）

    /// 主卡：完成度圆环 + 三个图标数据块 + 当前路段 + 伙伴台词。
    /// 视觉重点只给圆环一处（全卡最大的图形），其余数据用彩色图标块承载，避免整卡都是同一层级的文字。
    private func journeyCard(_ route: Route) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            routeHeader(route)

            // 视觉重心：圆环（进度） + 三个图标数据块。
            // 间距 36 而不是 16：一是圆环用 .stroke 画，外环会向框外各溢出半个线宽（约 5pt），
            // 视觉空隙比 spacing 小一截；二是这组数据块整体要靠右一点，卡片右侧才不至于空一截。
            HStack(alignment: .center, spacing: 36) {
                journeyRing

                VStack(alignment: .leading, spacing: 10) {
                    metricBlock(
                        symbol: "flag.checkered",
                        tint: Color.themeLeadGreen,
                        title: "已点亮节点",
                        value: litNodeText
                    )
                    metricBlock(
                        symbol: "mappin.and.ellipse",
                        tint: Color.themeAccentText,
                        title: "距终点",
                        value: Formatters.distance(remainingDistance)
                    )
                    metricBlock(
                        symbol: companion == nil ? "figure.walk" : "pawprint.fill",
                        tint: companionGap.tint,
                        title: companion == nil ? "今日步数" : "伙伴差距",
                        value: companion == nil ? "\(Formatters.steps(todaySteps)) 步" : companionGap.value,
                        valueColor: companionGap.valueColor
                    )
                }
            }

            if let segment {
                Divider().background(Color.themeTrack)
                HStack(spacing: 6) {
                    Image(systemName: "point.bottomleft.forward.to.point.topright.scurvepath")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.themeAccentText)
                    Text("当前路段")
                        .font(.themeCaption.weight(.semibold))
                        .foregroundStyle(Color.themeSecondaryText)
                    Spacer(minLength: 0)
                }
                JourneyRail(
                    segment: segment,
                    userDistance: userTotalDistance,
                    companion: companion.map { ($0.name, companionDistance) }
                )
            }

            // 伙伴台词贴在路段下方：让"路上的话"和"路"待在同一张卡里，不再悬空夹在两张卡之间。
            if let companion {
                Divider().background(Color.themeTrack)
                CompanionDialogueBubble(
                    companion: companion,
                    mood: companionMood,
                    text: dialogueEngine.dialogueForPosition(
                        userDistance: userTotalDistance,
                        companionDistance: companionDistance,
                        companion: companion
                    ),
                    backgroundColor: .clear
                )
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        .shadow(color: .black.opacity(0.05), radius: 12, x: 0, y: 5)
    }

    /// 卡片头部：线路徽章（暖色渐变方章）+ 线路名 + 已走里程 + 切换入口。
    private func routeHeader(_ route: Route) -> some View {
        HStack(spacing: 12) {
            Text(route.emoji)
                .font(.system(size: 24))
                .frame(width: 46, height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(
                            LinearGradient(
                                colors: [Color.themeAccent.opacity(0.24), Color.themeAccent.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(route.name).font(.themeSectionTitle)
                Text("已走 \(Formatters.kilometers(userTotalDistance)) / \(Formatters.kilometers(route.totalDistance)) km")
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
            }

            Spacer(minLength: 8)

            Button(action: onOpenRoutePicker) {
                Text("切换")
                    .font(.themeFootnote.weight(.semibold))
                    .foregroundStyle(Color.themeAccentText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.themeAccent.opacity(0.12))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("切换线路")
        }
    }

    /// 完成度圆环（全卡唯一的大图形），数字压在圆心。
    /// 内外双环（全卡唯一的大图形）：外环 = 你的进度，内环 = 伙伴的进度，环心是**你**的进度百分比。
    /// 两环共用同一比例尺（各自里程 / 线路总长），所以环的长短可以直接互相对照。
    private var journeyRing: some View {
        VStack(spacing: 6) {
            ZStack {
                ProgressRing(progress: routeProgress, size: 110, lineWidth: 10)

                if companion != nil {
                    ProgressRing(
                        progress: companionProgress,
                        colors: [
                            Color.themeCompanionMarker,
                            Color.themeCompanionMarker.opacity(0.7),
                            Color.themeCompanionMarker
                        ],
                        // 内环缩小到 84 且加粗到 9：两环之间的空隙从 6.5 收到约 3.5，
                        // 环更厚、更"贴"在一起，同时圆心仍留出约 75pt 放百分比。
                        size: 84,
                        lineWidth: 9
                    )
                }

                VStack(spacing: 0) {
                    Text("\(Int((routeProgress * 100).rounded()))%")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Color.themeAccentText)
                        .monospacedDigit()
                    Text("已完成")
                        .font(.themeCaption)
                        .foregroundStyle(Color.themeSecondaryText)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                companion == nil
                ? "本线路你已完成 \(Int((routeProgress * 100).rounded()))%"
                : "本线路你已完成 \(Int((routeProgress * 100).rounded()))%，\(companionNameText)已完成 \(Int((companionProgress * 100).rounded()))%"
            )

            // 图例：把两环颜色与"谁"对应起来，否则两圈颜色接近时读不出归属。
            HStack(spacing: 10) {
                ringLegendDot(color: Color.themeAccentText, text: "你")
                if companion != nil {
                    ringLegendDot(color: Color.themeCompanionMarker, text: companionNameText)
                }
            }
        }
    }

    private func ringLegendDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
                .lineLimit(1)
        }
    }

    private var companionNameText: String { companion?.name ?? "伙伴" }

    /// 图标数据块：彩色圆形图标底 + 小标题 + 大数值。
    private func metricBlock(
        symbol: String,
        tint: Color,
        title: String,
        value: String,
        valueColor: Color? = nil
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(tint.opacity(0.14))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeSecondaryText)
                Text(value)
                    .font(.themeBody.weight(.bold))
                    .foregroundStyle(valueColor ?? Color.themePrimaryText)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    /// 本线路完成度（0~1）。
    private var routeProgress: Double {
        guard let route, route.totalDistance > 0 else { return 0 }
        return min(max(userTotalDistance / route.totalDistance, 0), 1)
    }

    /// 伙伴在本线路的完成度（0~1），用于圆环内环。
    private var companionProgress: Double {
        guard let route, route.totalDistance > 0 else { return 0 }
        return min(max(companionDistance / route.totalDistance, 0), 1)
    }

    /// 距终点剩余里程。
    private var remainingDistance: Double {
        guard let route else { return 0 }
        return max(route.totalDistance - userTotalDistance, 0)
    }

    /// 已点亮节点数（含起点与当前站），与线路页口径一致。
    private var litNodeText: String {
        guard !nodes.isEmpty else { return "—" }
        let lit = nodes.filter { $0.status == .completed || $0.status == .current }.count
        return "\(lit)/\(nodes.count)"
    }

    /// 伙伴差距数据块：没有伙伴时该位置改展示今日步数，保持三行数据的版式稳定。
    private var companionGap: (value: String, tint: Color, valueColor: Color?) {
        guard let companion else { return ("", Color.themeAccentText, nil) }
        let gap = abs(userTotalDistance - companionDistance)
        if gap < 50 {
            return ("并驾齐驱", Color.themeAccentText, Color.themeAccentText)
        }
        if userTotalDistance > companionDistance {
            return ("领先 \(Formatters.distance(gap))", Color.themeLeadGreen, Color.themeLeadGreen)
        }
        return ("落后 \(Formatters.distance(gap))", Color.themeAccentText, Color.themeAccentText)
    }

    private var emptyRouteCard: some View {
        Button(action: onOpenRoutePicker) {
            HStack {
                Image(systemName: "map").font(.system(size: 24)).foregroundStyle(Color.themeAccentText)
                VStack(alignment: .leading, spacing: 4) {
                    Text("还没有选择线路").font(.themeSectionTitle)
                    Text("点击选择一条线路开始云旅行").font(.themeFootnote).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.gray.opacity(0.5))
            }
            .padding(16)
            .background(Color.themeCard)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 今日步数

    /// 紧凑卡：主数字是步数（不是百分比），"还差多少"用中性色，目标可点进设置修改。
    private var todayStepsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("今日步数").font(.themeSectionTitle)
                Spacer(minLength: 8)
                Button(action: onOpenSettings) {
                    HStack(spacing: 4) {
                        Text("目标 \(Formatters.steps(dailyStepGoal)) 步")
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

            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(isLoading ? "—" : Formatters.steps(todaySteps))
                    .font(.themeMetricLarge)
                    .foregroundStyle(Color.themePrimaryText)
                    .monospacedDigit()
                Text("步")
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
                Spacer(minLength: 8)
                Text(goalRemainingValue)
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(goalReached ? Color.themeLeadGreen : Color.themeSecondaryText)
                    .monospacedDigit()
            }

            goalProgressBar

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(secondaryMetricsText)
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeSecondaryText)
                    .monospacedDigit()
                Spacer(minLength: 8)
                Text(syncTimeText)
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeTertiaryText)
            }

            Text("距离来自「健康」，消耗与时长按步数估算")
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
    }

    /// 进度条：进度为 0 时不画色块，一旦有步数就至少留一个小圆头，避免"看着像没走"。
    private var goalProgressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.themeTrack)
                if goalProgress > 0 {
                    Capsule()
                        .fill(Color.themeAccent)
                        .frame(width: max(geo.size.width * goalProgress, 6))
                }
            }
        }
        .frame(height: 8)
        .animation(.easeOut(duration: 0.5), value: goalProgress)
        .accessibilityHidden(true)
    }

    /// 目标差值：已完成时改为正向表述，避免出现"还差 0 步"。
    private var goalRemainingValue: String {
        if isLoading { return "—" }
        let remaining = dailyStepGoal - todaySteps
        return remaining > 0 ? "还差 \(Formatters.steps(remaining)) 步" : "已达标 🎉"
    }

    /// 次级指标合并成一行，避免与上方数字重复标题。
    private var secondaryMetricsText: String {
        guard !isLoading else { return "正在读取「健康」数据…" }
        return "\(Formatters.kilometers(todayDistance)) km · \(displayCalories) kcal · \(displayActiveMinutes) 分钟"
    }

    /// 数据新鲜度：让用户知道"刚同步过"。
    private var syncTimeText: String {
        guard let lastSyncAt else { return "尚未同步" }
        return "\(lastSyncAt.formatted(date: .omitted, time: .shortened)) 同步"
    }

    // MARK: - 近 7 天

    /// 微柱图：只回答"最近七天达标了几天"，逐柱里程交给线路页与今日卡，不再重复。
    private var weeklyTrendCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("近 7 天").font(.themeSectionTitle)
                Spacer(minLength: 8)
                Text("目标 \(Formatters.steps(dailyStepGoal)) 步 / 天")
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
            }

            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(weeklyDisplayData.enumerated()), id: \.offset) { _, item in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(item.isReachedGoal ? Color.themeAccent : Color.themeAccent.opacity(0.28))
                            .frame(width: 14, height: barHeight(for: item.steps))
                            .frame(height: chartHeight, alignment: .bottom)
                        Text(item.weekday)
                            .font(.themeCaption)
                            .foregroundStyle(item.isToday ? Color.themeAccentText : Color.themeTertiaryText)
                            .frame(height: 16)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .overlay(alignment: .bottom) {
                // 目标基准线：底部对齐柱区后向上偏移（星期标签 16 + 间距 4）
                DashedLine()
                    .stroke(Color.themeTertiaryText.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .frame(height: 1)
                    .padding(.bottom, goalLineHeight + 20)
                    .allowsHitTesting(false)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(weeklyAccessibilityLabel)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
    }

    private var weeklyAccessibilityLabel: String {
        let days = weeklyDisplayData.map { "\($0.weekday) \(Formatters.steps($0.steps)) 步" }
        return "近 7 天步数，目标 \(Formatters.steps(dailyStepGoal)) 步。" + days.joined(separator: "，")
    }

    /// 图表可用柱高（不含底部星期标签）
    private var chartHeight: CGFloat { 44 }

    /// 目标线相对底部的像素高度
    private var goalLineHeight: CGFloat {
        barHeight(for: dailyStepGoal)
    }

    /// 每周展示数据（从 weeklyData 映射）
    private var weeklyDisplayData: [(steps: Int, weekday: String, isToday: Bool, isReachedGoal: Bool)] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekdayLabels = ["日", "一", "二", "三", "四", "五", "六"]

        return weeklyData.map { record in
            let weekday = calendar.component(.weekday, from: record.date)
            return (
                steps: record.steps,
                weekday: weekdayLabels[weekday - 1],
                isToday: calendar.isDate(record.date, inSameDayAs: today),
                isReachedGoal: dailyStepGoal > 0 && record.steps >= dailyStepGoal
            )
        }
    }

    private func barHeight(for steps: Int) -> CGFloat {
        let maxSteps = max(weeklyData.map { $0.steps }.max() ?? 1, dailyStepGoal)
        guard maxSteps > 0 else { return 4 }
        return max(CGFloat(steps) / CGFloat(maxSteps) * chartHeight, 4)
    }
}

/// 虚线（用于图表目标基准线）。
private struct DashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
