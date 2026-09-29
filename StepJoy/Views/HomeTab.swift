//
//  HomeTab.swift
//  StepJoy
//
//  职责：首页 Tab（「旅程优先」版式）：旅程卡 → 今日步数 → 近 7 天。
//       首屏主角是"我走到哪了"：旅程卡用内外双环当唯一的大图形（外环你、内环伙伴，环心是你的完成度），
//       右侧三个带彩色图标的数据块给出已点亮节点 / 距终点 / 伙伴差距；
//       卡片下半部分是当前路段的位置条（起点 → 下一站、你与伙伴的标记、差额）与伙伴台词。
//       位置条原先独立成"当前路段"卡，现已并入旅程卡：两者回答的是同一个问题
//       （我走到哪了 / 这一段还剩多远），合并后首页少一张卡、进度为 0 的第一天也仍有内容可看。
//       顶部标题只讲状态，不重复线路名——线路信息集中在主卡里，顶部不再出现第二处线路文字。
//       今日步数压成一张紧凑卡：主数字是步数而不是百分比，目标未达成时只说还差多少步。
//       近 7 天卡同一份周数据提供「步数 / 距离」两个页签：切换即换口径，且每天都直接给出具体数字值。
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
    /// 今日数据是否已经读到（当日读取成功过）。
    /// false 时今日卡显示占位与提示：既可能是"今天还没走"，也可能是"健康数据还没更新"，
    /// 直接显示 0 会把前者当成事实，显示昨天的数字更是错的。
    let todayDataFresh: Bool
    /// 首次加载中（健康数据尚未返回）：展示占位而不是直接显示 0
    let isLoading: Bool
    /// 最近一次成功同步时间（nil 表示尚未同步）
    let lastSyncAt: Date?
    /// 读取/同步失败时的提示文案（nil 表示无错误）
    let errorMessage: String?
    /// 重新申请健康数据授权：系统无法再弹窗时应引导用户前往系统设置
    let onRequestAuthorization: () -> Void
    let onOpenSettings: () -> Void

    /// 近 7 天卡当前选中的指标页签（步数 / 距离）。
    private let dialogueEngine = CompanionDialogueEngine()
    private let moodEngine = CompanionMoodEngine()
    /// 点气泡换一句：当前话术在"同场景候选"里的偏移量（换场景后归零，见 onChange）。
    @State private var dialogueVariantOffset = 0

    /// 今日活动能量（按步数估算：本 App 只读步数与步行距离，不读取能量/锻炼数据）。
    private var displayCalories: Int { Int(todayCalories) }
    /// 今日锻炼分钟（按步数估算，口径同 displayCalories）。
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
    /// 走完线路时的"换一条继续"由 completionCard 承接（那里有数据 + 明确入口），标题只说状态。
    /// 没有特别状态可讲时，用一条当天固定的经典励志语录收尾（见 DailyQuote）。
    ///
    /// 直接读 DailyQuote（它在内部按"日期 + UserDefaults"记住今天选中的那一条）而不是存进 @State：
    /// 同一天里无论重算多少次、重启多少次都返回同一句，跨天自动换，且不会与前一天重复。
    private var dailyQuote: String {
        DailyQuote.quote()
    }

    private var greetingHeadline: String {
        // 数据未回来时不猜状态：否则已走 1 万步的用户会先看到"今天也走一走吧"再跳走。
        if isLoading { return "正在读取今天的步数…" }
        if routeProgress >= 1 {
            return "这条线路走完了"
        }
        if goalReached {
            return "今日目标已达成，走得很漂亮"
        }
        if todaySteps == 0 {
            return "今天也走一走吧"
        }
        return dailyQuote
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

    // MARK: - 伙伴话术（点气泡换一句）

    /// 当前相对位置对应的场景。气泡的候选池与首页台词同源：换句只在这个场景内循环，
    /// 不会从"并驾齐驱"跳到"你领先"的台词。
    private func dialogueScene(for companion: Companion) -> DialogueScene {
        dialogueEngine.sceneForPosition(
            userDistance: userTotalDistance,
            companionDistance: companionDistance
        )
    }

    /// 当前台词：当天稳定挑中的那句，加上用户点出来的偏移量。
    private func dialogueText(for companion: Companion) -> String {
        dialogueEngine.dialogueForPosition(
            userDistance: userTotalDistance,
            companionDistance: companionDistance,
            companion: companion,
            variantOffset: dialogueVariantOffset
        )
    }

    /// 同一场景下是否还有别的候选。只有一句时不给点击入口，避免"点了没反应"。
    private func canCycleDialogue(for companion: Companion) -> Bool {
        dialogueEngine.dialogueLines(for: dialogueScene(for: companion), companion: companion).count > 1
    }

    /// 换一句：在候选里向后挪一位，超出自动回绕。
    private func cycleDialogue(for companion: Companion) {
        let count = dialogueEngine.dialogueLines(for: dialogueScene(for: companion), companion: companion).count
        guard count > 1 else { return }
        withAnimation(.easeInOut(duration: 0.15)) {
            dialogueVariantOffset = (dialogueVariantOffset + 1) % count
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    if AppDiagnostics.isStorageDegraded { storageDegradedCard }
                    if authorizationDenied { authorizationCard }
                    // 授权类问题已由降级卡说明，不再同时叠一张"数据读取失败"，避免两张卡各说各话。
                    if let errorMessage, !authorizationDenied { errorCard(errorMessage) }
                    if let route = route {
                        journeyCard(route)
                        if routeProgress >= 1 { completionCard(route) }
                    } else {
                        emptyRouteCard
                    }
                    todayStepsCard
                    WeeklyTrendCard(
                        weeklyData: weeklyData,
                        dailyStepGoal: dailyStepGoal,
                        isLoading: isLoading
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
        // 顶对齐：语录折成两行时，右侧菜单按钮仍留在右上角，不会被挤到中间。
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(greeting).font(.themeBody).foregroundStyle(.secondary)
                Text(greetingHeadline)
                    .font(.themePageTitle)
                    // 语录长短不一：最多折两行、长句轻微缩小，不做省略号截断，也不挤压右侧按钮。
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
        }
        .padding(.top, 8)
    }

    /// 健康数据不可用时的降级卡片：给出明确的授权入口，避免首页静默显示 0。
    /// 系统弹窗只会在"从未回应过"时出现；用户一旦拒绝过，系统不再弹窗，
    /// 必须在卡片里写清手动开启的路径，否则点「去授权」只会落到没有健康开关的 App 设置页。
    private var authorizationCard: some View {
        infoCard(
            icon: "heart.text.square",
            title: "还没读到健康数据",
            message: "步数与距离来自「健康」App。若系统没再弹窗，请到 设置 → 隐私与安全性 → 健康 → 步里，打开「步数」与「步行 + 跑步距离」，再回到首页下拉刷新。",
            actionTitle: "去授权",
            action: onRequestAuthorization
        )
    }

    /// 本地存储降级提示：容器创建失败时会退到内存存储（本次数据不会保存），必须让用户知道。
    private var storageDegradedCard: some View {
        infoCard(
            icon: "externaldrive.badge.exclamationmark",
            title: "本地数据暂时无法读取",
            message: "App 已进入临时模式：本次的进度与设置不会被保存。建议重启 App；若仍如此，请通过「反馈与联系」告诉我们。",
            actionTitle: nil,
            action: {}
        )
    }

    /// 首页提示卡的统一版式（授权降级 / 存储降级）。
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
                    .background(Color.themeAccentFill)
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
                        value: companion == nil ? todayStepsText : companionGap.value,
                        valueColor: companionGap.valueColor
                    )
                }
            }

            // 当前路段的位置条（起点/下一站 + 你与伙伴的标记）：原先独立成卡，
            // 现在直接跟在进度环下面——"我走到哪了"与"这一段还剩多远"本来就在回答同一个问题。
            if let segment {
                Divider().background(Color.themeTrack)
                JourneyRail(
                    segment: segment,
                    userDistance: userTotalDistance,
                    companion: companion.map { ($0.name, companionDistance) }
                )
            }

            // 伙伴台词放在位置条下方：它讲的是"我俩谁前谁后"，与上面的标记同源。
            if let companion {
                Divider().background(Color.themeTrack)
                CompanionDialogueBubble(
                    companion: companion,
                    mood: companionMood,
                    text: dialogueText(for: companion),
                    // 点一下换一句：只在同一场景内有别的候选时才给点击入口，
                    // 否则点了没反应会像坏了一样（见 CompanionDialogueBubble 的渲染分支）。
                    onTap: canCycleDialogue(for: companion) ? { cycleDialogue(for: companion) } : nil,
                    backgroundColor: .clear
                )
                // 换场景（领先 ↔ 落后 ↔ 并驾齐驱）后从当天稳定挑中的那句重新开始，
                // 避免"上一场景翻到第 7 句、新场景接着第 7 句"这种断章取义。
                .onChange(of: dialogueScene(for: companion)) { _, _ in
                    dialogueVariantOffset = 0
                }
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
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.themeAccent.opacity(0.12))
                    .clipShape(Capsule())
                    // 视觉仍是小胶囊，但把可点区域撑到 44pt 以上（HIG 最小可点区域）。
                    .contentShape(Rectangle().inset(by: -9))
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
                    Text("\(Formatters.percentText(routeProgress * 100))%")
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
                ? "本线路你已完成 \(Formatters.percentText(routeProgress * 100))%"
                : "本线路你已完成 \(Formatters.percentText(routeProgress * 100))%，\(companionNameText)已完成 \(Formatters.percentText(companionProgress * 100))%"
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

    /// 本线路完成度（0~1）。口径与线路页「整体进度」卡、桌面组件一致：
    /// 分母统一走线路总长（见 Route.overallProgressFraction），取整统一四舍五入。
    private var routeProgress: Double {
        guard let route else { return 0 }
        return route.overallProgressFraction(doneDistance: userTotalDistance)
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

    /// 已点亮节点数（里程已走过，**不含起点**，含走完的终点），与线路页、我的旅程、桌面组件口径一致。
    ///
    /// 分母同样是「不含起点」的可点亮节点数——起点是出发位置，不算走出来的成果；
    /// 线路节点不足两个时没有可点亮的节点，给占位符避免出现「0/0」。
    private var litNodeText: String {
        let total = RouteDisplayBuilder.litNodeTotal(nodes)
        guard total > 0 else { return "—" }
        return "\(RouteDisplayBuilder.litNodeCount(nodes, doneDistance: userTotalDistance))/\(total)"
    }

    /// 伙伴差距数据块：没有伙伴时该位置改展示今日步数，保持三行数据的版式稳定。
    private var companionGap: (value: String, tint: Color, valueColor: Color?) {
        guard companion != nil else { return ("", Color.themeAccentText, nil) }
        let state = CompanionGap.state(userDistance: userTotalDistance, companionDistance: companionDistance)
        switch state.side {
        case .tied:
            return ("并驾齐驱", Color.themeAccentText, Color.themeAccentText)
        case .user:
            return (CompanionGap.text(state), Color.themeLeadGreen, Color.themeLeadGreen)
        case .companion:
            return (CompanionGap.text(state), Color.themeAccentText, Color.themeAccentText)
        }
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
                Image(systemName: "chevron.right").foregroundStyle(Color.themeTertiaryText)
            }
            .padding(16)
            .background(Color.themeCard)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 走完线路的承接卡

    /// 走完整条线路后的承接：之前只有一个横幅 + 一句标题，用户看到 100% 之后没有任何可做的事。
    /// 这里补上成就数据与明确的下一步入口，让"完成"变成一个可以停留、可以继续的状态。
    private func completionCard(_ route: Route) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("🏁").font(.system(size: 24))
                VStack(alignment: .leading, spacing: 2) {
                    Text("你走完了整条线路")
                        .font(.themeSectionTitle)
                        .foregroundStyle(Color.themePrimaryText)
                    Text(route.name)
                        .font(.themeFootnote)
                        .foregroundStyle(Color.themeSecondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
            }

            HStack(spacing: 12) {
                completionMetric(
                    title: "全程",
                    value: "\(Formatters.kilometersRounded(route.totalDistance)) km"
                )
                Divider().frame(height: 32)
                completionMetric(
                    title: "点亮节点",
                    value: litNodeText
                )
            }

            Button(action: onOpenRoutePicker) {
                Text("换一条线路继续")
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.themeAccentFill)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("换一条线路继续")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        .shadow(color: .black.opacity(0.06), radius: 12, x: 0, y: 5)
        .accessibilityElement(children: .contain)
    }

    private func completionMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.themeCaption)
                .foregroundStyle(Color.themeSecondaryText)
            Text(value)
                .font(.themeBody.weight(.bold))
                .foregroundStyle(Color.themeLeadGreen)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                Text(displayTodaySteps)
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

            // 步数涨、线路不动：跑步机/室内走动这类运动没有「步行+跑步距离」记录。
            // 这是最容易被当成"数据坏了"的场景，需要就地说清楚，而不是只写在帮助页里。
            if !isLoading, todaySteps > 0, todayDistance < 1 {
                Text("今天的步数没有对应的「步行 + 跑步距离」（例如跑步机、室内走动），所以线路暂时不会前进。")
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeAccentText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("距离来自「健康」，消耗与时长按步数估算。线路进度按步行距离累计，与这里的步数目标无关。")
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
    }

    /// 进度条：进度为 0 时不画色块，一旦有步数就至少留一个小圆头，避免"看着像没走"。
    private var goalProgressBar: some View {
        ProgressTrack(progress: goalProgress, height: 8, minimumFillWidth: 6)
    }

    /// 目标差值：已完成时改为正向表述，避免出现"还差 0 步"。
    private var goalRemainingValue: String {
        if isLoading || !todayDataFresh { return "—" }
        let remaining = dailyStepGoal - todaySteps
        return remaining > 0 ? "还差 \(Formatters.steps(remaining)) 步" : "已达标 🎉"
    }

    /// 今日步数：没读到今天的值时给占位，不把 0 或昨天的数字当成事实。
    private var displayTodaySteps: String {
        guard !isLoading, todayDataFresh else { return "—" }
        return Formatters.steps(todaySteps)
    }

    /// 主卡里那格「今日步数」：与下方今日步数卡同一口径。
    /// 之前这里直接读 `todaySteps`，跨天后（或当日读取失败时）内存里还留着昨天的数字，
    /// 于是同一屏上"卡片显示 —、主卡却写着昨天的步数"，看起来像步数自己变了。
    private var todayStepsText: String {
        guard !isLoading, todayDataFresh else { return "—" }
        return "\(Formatters.steps(todaySteps)) 步"
    }

    /// 次级指标合并成一行，避免与上方数字重复标题。
    private var secondaryMetricsText: String {
        guard !isLoading else { return "正在读取「健康」数据…" }
        guard todayDataFresh else { return "健康数据还没更新，下拉刷新试试" }
        return "\(Formatters.kilometers(todayDistance)) km · \(displayCalories) kcal · \(displayActiveMinutes) 分钟"
    }

    /// 数据新鲜度：让用户知道"刚同步过"。
    private var syncTimeText: String {
        guard let lastSyncAt else { return "尚未同步" }
        return "\(lastSyncAt.formatted(date: .omitted, time: .shortened)) 同步"
    }
}
