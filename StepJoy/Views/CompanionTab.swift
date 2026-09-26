//
//  CompanionTab.swift
//  StepJoy
//
//  职责：伙伴 Tab（伙伴信息 + 心情 + 差距 + 位置设置 + 旅行日记 + 超越记录），只做展示与事件转发。
//       本页不提供菜单/设置入口：设置统一从首页进入，避免同一个入口在多处出现。
//  视觉层次：伙伴信息卡是主角（暖底 + 投影 + 全页最大数字），
//       线路对比卡是差异化内容，今日数据与入口类信息降为次级，避免整页同质白块。
//  依赖：CompanionAnimationView、CompanionPositionSheet、DiaryListView、
//       CompanionProgressCalculator、CompanionMoodEngine。
//  被谁使用：RootTabView。
//

import SwiftUI
import SwiftData

struct CompanionTab: View {
    let companion: Companion?
    let route: Route?
    /// 用户在当前线路的累计距离（米），由 RootTabView 从 RouteProgress 传入
    let userDistance: Double
    /// 用户昨天步数：影子模式下即伙伴的每日目标（数据不足时为 nil）
    let userYesterdaySteps: Int?
    let companionDistance: Double
    let onOpenPicker: () -> Void
    /// 调整伙伴位置（米，界面显示位置）：持久化由 RootTabView 的 CompanionProgressService 完成
    let onUpdatePosition: (Double) -> Void

    /// 仅用于只读展示（伙伴今日增量 = 总距离 - 历史累计）；写入走 onUpdatePosition。
    @Query private var companionProgresses: [CompanionRouteProgress]
    @Query private var overtakeEvents: [OvertakeEvent]

    @State private var showPositionSheet = false
    @State private var showDiary = false

    private let moodEngine = CompanionMoodEngine()

    /// 伙伴在当前线路的历史累计进度
    private var currentCompanionProgress: CompanionRouteProgress? {
        guard let companion = companion, let route = route else { return nil }
        return companionProgresses.first { $0.companion.id == companion.id && $0.route.id == route.id }
    }

    /// 伙伴今日行进距离（总距离 - 历史累计）
    private var companionTodayDistance: Double {
        max(companionDistance - (currentCompanionProgress?.totalDistance ?? 0), 0)
    }

    /// 伙伴今日步数（按每步0.7米估算）
    private var companionTodaySteps: Int {
        Int(companionTodayDistance / CompanionProgressCalculator.metersPerStep)
    }

    /// 伙伴每日目标步数
    private var companionDailyTarget: Int {
        guard let companion = companion else { return 6000 }
        return CompanionProgressCalculator().todayTargetSteps(
            for: companion,
            userYesterdaySteps: userYesterdaySteps
        )
    }

    /// 领先距离（正数=用户领先，负数=伙伴领先）
    private var gapDistance: Double {
        userDistance - companionDistance
    }

    /// 领先距离的绝对值（用于文案展示）
    private var gap: Double {
        abs(gapDistance)
    }

    /// 领先状态文案。
    /// 距离一律取绝对值：伙伴领先时原先直接格式化了带符号的差值，显示成"伙伴领先 -800.0km"，
    /// 那个负号是数值符号而不是分隔符，容易被读成"负 800 公里"，这里改为只输出距离本身。
    private var gapText: String {
        // 与首页对比卡一致：差距小于 50 m 视为并驾齐驱，避免出现"领先 3 m"这类噪声。
        if gap < 50 {
            return "并驾齐驱"
        }
        let distance = Formatters.distance(gap)
        if gapDistance > 0 {
            return "你领先 \(distance)"
        }
        return "伙伴领先 \(distance)"
    }

    /// 领先状态颜色
    private var gapColor: Color {
        if gap < 50 { return Color.themeAccentText }
        return gapDistance > 0 ? Color.themeLeadGreen : Color.themeAccentText
    }

    /// 伙伴心情
    private var mood: CompanionMood {
        moodEngine.calculateMood(userDistance: userDistance, companionDistance: companionDistance)
    }

    /// 当前线路的超越事件
    private var routeOvertakeEvents: [OvertakeEvent] {
        guard let companion = companion, let route = route else { return [] }
        return overtakeEvents.filter { $0.companion.id == companion.id && $0.route.id == route.id }
    }

    /// 用户超越伙伴次数
    private var userOvertakeCount: Int {
        routeOvertakeEvents.filter { $0.type == .userOvertakes }.count
    }

    /// 伙伴超越用户次数
    private var companionOvertakeCount: Int {
        routeOvertakeEvents.filter { $0.type == .companionOvertakes }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let companion = companion {
                    VStack(spacing: 14) {
                        // 主角卡：伙伴身份 + 本线路累计
                        companionInfoCard(companion)

                        // 差异化内容：和用户的相对位置
                        if let route = route {
                            routeComparisonCard(route, companion: companion)
                        }

                        // 今日数据（步数 + 距离合并为一张卡，降低卡片数量）
                        companionTodayCard(companion)

                        // 入口类信息合并成一组，与内容卡区分开
                        actionGroupCard

                        // 超越记录
                        overtakeRecordCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                } else {
                    emptyState
                }
            }
            .background(Color.themeBackground)
            .navigationTitle("伙伴")
            .navigationBarTitleDisplayMode(.inline)
            // 调整位置属于"任务型弹层"，用 sheet 支持下滑关闭，与其它弹层保持一致。
            .sheet(isPresented: $showPositionSheet) {
                if let route = route {
                    CompanionPositionSheet(
                        route: route,
                        currentDistance: companionDistance,
                        userDistance: userDistance,
                        onConfirm: { newDistance in
                            onUpdatePosition(newDistance)
                            showPositionSheet = false
                        },
                        onCancel: { showPositionSheet = false }
                    )
                }
            }
            .sheet(isPresented: $showDiary) {
                DiaryListView(companion: companion, route: route)
            }
        }
    }

    // MARK: - 伙伴信息卡

    private func companionInfoCard(_ companion: Companion) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                CompanionAnimationView(companion: companion, mood: mood, size: 84)
                    .background(
                        Circle()
                            .fill(Color.themeAccent.opacity(0.1))
                            .frame(width: 96, height: 96)
                    )
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(companion.name)
                            .font(.themePageTitle)
                        Text(mood.emoji)
                            .font(.system(size: 17))
                    }
                    Text("\(companion.personality.title) · \(companion.mode.title)")
                        .font(.themeBody)
                        .foregroundStyle(.secondary)
                    if companion.mode == .fixed {
                        // 强度行直通选择器：自定义强度也在这里被看见（预设档位之外的数值一眼可辨）。
                        Button(action: onOpenPicker) {
                            HStack(spacing: 6) {
                                Text("每日 \(Formatters.steps(companion.dailySteps)) 步")
                                    .font(.themeFootnote)
                                    .foregroundStyle(Color.themeAccentText)
                                Text("调整")
                                    .font(.themeCaption.weight(.semibold))
                                    .foregroundStyle(Color.themeAccentText)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(Color.themeAccent.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("每日 \(Formatters.steps(companion.dailySteps)) 步，点击调整强度")
                    }
                }
                Spacer()
                // 更换伙伴：复用同一张选择器并回填当前配置，解决"选定后无法更改"的断链。
                Button(action: onOpenPicker) {
                    Text("更换")
                        .font(.themeFootnote.weight(.semibold))
                        .foregroundStyle(Color.themeAccentText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.themeAccent.opacity(0.1))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("更换同行伙伴")
            }

            // 主角数字：伙伴在本线路的累计里程（全页最大，替代原先 14pt 的弱化展示）
            if route != nil {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Formatters.kilometers(companionDistance))
                        .font(.themeMetricHero)
                        .foregroundStyle(Color.themeAccentText)
                        .monospacedDigit()
                    Text("km · 本线路累计")
                        .font(.themeFootnote)
                        .foregroundStyle(Color.themeSecondaryText)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("伙伴在本线路已走 \(Formatters.kilometers(companionDistance)) 公里")
            }

            // 心情描述
            HStack {
                Image(systemName: "heart.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.themeAccentText)
                Text(moodEngine.moodDescription(mood, companionName: companion.name, gap: gapDistance))
                    .font(.themeFootnote)
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
        // 全部卡片统一白底后，主角卡靠投影抬起来，与下面的普通白卡拉开层级
        .shadow(color: .black.opacity(0.06), radius: 14, x: 0, y: 6)
    }

    // MARK: - 线路位置对比

    private func routeComparisonCard(_ route: Route, companion: Companion) -> some View {
        // 与首页对比卡一致：差距小于全程 10% 时切换为局部放大窗口，
        // 否则长线路上"相差几十公里"也会显示成两个重叠的圆点。
        let window = GapTrackWindow.make(
            userDistance: userDistance,
            companionDistance: companionDistance,
            totalDistance: route.totalDistance
        )
        let markerInset: CGFloat = 20

        return VStack(alignment: .leading, spacing: 14) {
            // 顶部：线路名 + 领先状态
            HStack(spacing: 8) {
                Text(route.name).font(.themeSectionTitle).foregroundStyle(Color.themePrimaryText)
                Spacer(minLength: 0)
                Text(gapText).font(.themeBody.weight(.semibold)).foregroundStyle(gapColor)
            }

            // 进度条 + 双标记（按窗口刻度定位；GeometryReader 注入实际宽度，避免依赖 UIScreen）
            GeometryReader { geo in
                let usableWidth = max(geo.size.width - markerInset * 2, 1)
                ZStack(alignment: .leading) {
                    // 轨道
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.themeTrack)
                        .frame(height: 12)

                    // 伙伴标记（小圈 + 爪印，与用户标记在颜色和形状上都可区分）
                    Circle()
                        .fill(Color.themeCompanionMarker)
                        .frame(width: 28, height: 28)
                        .overlay(Circle().stroke(Color.themeCard, lineWidth: 3))
                        .overlay(
                            Image(systemName: "pawprint.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Color.themePrimaryText.opacity(0.6))
                        )
                        .offset(x: markerInset + CGFloat(window.ratio(for: companionDistance)) * usableWidth - 14)
                        .zIndex(1)

                    // 用户标记（大圈 + 人形）
                    Circle()
                        .fill(Color.themeAccentText)
                        .frame(width: 38, height: 38)
                        .overlay(Circle().stroke(Color.themeCard, lineWidth: 4))
                        .overlay(
                            Image(systemName: "person.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                        )
                        .offset(x: markerInset + CGFloat(window.ratio(for: userDistance)) * usableWidth - 19)
                        .zIndex(2)
                }
            }
            .frame(height: 38)
            .padding(.horizontal, 4)

            // 两人绝对位置：左 = 靠后的一方（与轨迹上的左右顺序一致），避免标签互相压住
            HStack(spacing: 12) {
                comparisonTag(isUser: userDistance <= companionDistance, companion: companion)
                Spacer(minLength: 0)
                comparisonTag(isUser: userDistance > companionDistance, companion: companion)
            }

            // 底部刻度：放大时显示窗口范围，否则显示起点与全程
            HStack {
                Text(window.isZoomed
                     ? "\(Formatters.distance(window.start)) – \(Formatters.distance(window.end))"
                     : "起点 0 km")
                Spacer()
                Text("全程 \(Formatters.kilometersRounded(route.totalDistance)) km")
            }
            .font(.themeFootnote)
            .foregroundStyle(Color.themeSecondaryText)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Color.themeCard))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(comparisonAccessibilityText(window: window))
    }

    private func comparisonTag(isUser: Bool, companion: Companion) -> some View {
        HStack(spacing: 4) {
            if isUser {
                Image(systemName: "person.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.themeAccentText)
                Text("你")
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeSecondaryText)
            } else {
                Text(companion.type.emoji)
                    .font(.system(size: 12))
                Text(companion.name)
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeSecondaryText)
            }
            Text(Formatters.distance(isUser ? userDistance : companionDistance))
                .font(.themeCaption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Color.themePrimaryText)
        }
        .lineLimit(1)
    }

    private func comparisonAccessibilityText(window: GapTrackWindow) -> String {
        let zoomNote = window.isZoomed ? "，当前为局部放大显示" : ""
        return "你已走 \(Formatters.distance(userDistance))，\(companionNameText)已走 \(Formatters.distance(companionDistance))，\(gapText)\(zoomNote)"
    }

    private var companionNameText: String {
        companion?.name ?? "伙伴"
    }

    // MARK: - 伙伴今日数据（步数 + 距离合并为一张卡）

    /// 两张窄卡合并成一张两列卡：卡片数量少了，数字也降到 22pt，不再与主角数字抢焦点。
    private func companionTodayCard(_ companion: Companion) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("伙伴今日")
                .font(.themeSectionTitle)
                .foregroundStyle(Color.themeSecondaryText)

            HStack(spacing: 12) {
                todayMetric(
                    title: "步数",
                    value: Formatters.steps(companionTodaySteps),
                    caption: "目标 \(Formatters.steps(companionDailyTarget)) · 还需 \(Formatters.steps(max(companionDailyTarget - companionTodaySteps, 0)))",
                    valueColor: Color.themeAccentText
                )
                Divider().frame(height: 46)
                todayMetric(
                    title: "距离",
                    value: "\(Formatters.kilometers(companionTodayDistance)) km",
                    caption: CompanionProgressCalculator.activeTimeText,
                    valueColor: Color.themePrimaryText
                )
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }

    private func todayMetric(
        title: String,
        value: String,
        caption: String,
        valueColor: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.themeFootnote)
                .foregroundStyle(Color.themeSecondaryText)
            Text(value)
                .font(.themeMetricMedium)
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(caption)
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 入口组（调整位置 / 旅行日记）

    /// 两个入口合并成一张卡（中间加分隔线）：入口类信息是"操作"，不该和内容卡同样重。
    /// 更新伙伴位置的持久化已上移至 CompanionProgressService（经 RootTabView 转发）。
    private var actionGroupCard: some View {
        VStack(spacing: 0) {
            actionRow(
                icon: "location.circle.fill",
                title: "调整伙伴位置",
                subtitle: "回到起点 / 和我平齐 / 微调",
                action: { showPositionSheet = true }
            )
            Divider()
                .background(Color.themeTrack)
                .padding(.leading, 48)
            actionRow(
                icon: "book.fill",
                title: "旅行日记",
                subtitle: "伙伴记录的旅途故事",
                action: { showDiary = true }
            )
        }
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }

    private func actionRow(
        icon: String,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(Color.themeAccentText)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.themeBody.weight(.semibold))
                    Text(subtitle)
                        .font(.themeFootnote)
                        .foregroundStyle(Color.themeSecondaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.gray.opacity(0.45))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 超越记录（真实数据）

    private var overtakeRecordCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("超越记录")
                .font(.themeSectionTitle)
            HStack(spacing: 20) {
                VStack(spacing: 4) {
                    Text("\(userOvertakeCount)")
                        .font(.themeMetricMedium)
                        .foregroundStyle(Color.themeLeadGreen)
                    Text("你超越伙伴")
                        .font(.themeCaption)
                        .foregroundStyle(.secondary)
                }
                Divider()
                    .frame(height: 40)
                VStack(spacing: 4) {
                    Text("\(companionOvertakeCount)")
                        .font(.themeMetricMedium)
                        .foregroundStyle(Color.themeAccentText)
                    Text("伙伴超越你")
                        .font(.themeCaption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            // 最近超越记录
            if let latest = routeOvertakeEvents.sorted(by: { $0.date > $1.date }).first {
                HStack {
                    Image(systemName: latest.type == .userOvertakes ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                        .foregroundStyle(latest.type == .userOvertakes ? .green : Color.themeAccent)
                    Text(latest.type.title)
                        .font(.themeFootnote)
                    Spacer()
                    Text(latest.date, style: .relative)
                        .font(.themeCaption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 4)
            }
        }
        .padding(14)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }

    // MARK: - 空状态

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "pawprint")
                .font(.system(size: 48))
                .foregroundStyle(Color.themeAccent.opacity(0.5))
            Text("还没有同行伙伴")
                .font(.themeSectionTitle)
            Text("选择一个伙伴，和你一起走线路")
                .font(.themeBody)
                .foregroundStyle(.secondary)
            Button(action: onOpenPicker) {
                Text("选择伙伴")
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .background(Color.themeAccentText)
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }
}
