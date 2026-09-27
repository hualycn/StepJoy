//
//  OnboardingFlow.swift
//  StepJoy
//
//  职责：首次启动 5 步引导（欢迎 → 授权健康数据 → 选择线路 → 选择伙伴 → 一切就绪），全屏展示。
//       授权放在引导内由用户主动触发，避免系统弹窗盖在欢迎页上；
//       线路选择允许跳过，并提供步骤指示与返回上一步。
//       选择线路那一步会就地给出「约 N 天」，把"步数 → 里程 → 时间"的换算讲明白；
//       收口页复述本次选择并说明接下来做什么，是 onComplete 的唯一触发点。
//  依赖：Route、RouteLibrary（线路分组）、Companion、CompanionPickerSheet。
//  被谁使用：RootTabView。
//

import SwiftUI

struct OnboardingFlow: View {
    let routes: [Route]
    /// 用户昨天步数：影子模式的选择门槛（nil / 0 表示没有昨天的原始记录，不可选）。
    let yesterdaySteps: Int?
    /// 近 7 天日均行进距离（米）：选线路那一步的「约 N 天」估算基准，0 表示还没有可用数据。
    let averageDailyDistance: Double
    /// 由引导页主动触发健康数据授权（内部会请求 HealthKit 授权并同步）。
    let onRequestHealthAuthorization: () async -> Void
    /// 引导结束：回传用户选择的线路与伙伴（都可能为 nil，表示跳过）。
    /// 只在收口页的「开始走路」里触发——选完伙伴不再直接结束引导。
    /// 授权请求已在「授权并继续」那一步由 onRequestHealthAuthorization 完成，
    /// 用户选择"暂不授权"时这里不会再弹系统框，只在首页展示降级卡片。
    let onComplete: (Route?, Companion?) -> Void

    /// 引导步骤。数字即顺序，按钮一律用 `Step.xxx.rawValue` 赋值——
    /// 之前用裸数字时"下一步"写成了当前步自己的编号，点下去等于原地重设，页面看起来毫无反应。
    private enum Step: Int, CaseIterable {
        case welcome
        case healthAuthorization
        case routeSelection
        case companionSelection
        /// 收口页：把"选了哪条线路、哪位伙伴"和"接下来做什么"讲清楚，再交给首页。
        case ready
    }

    @State private var step: Int = Step.welcome.rawValue
    @State private var selectedRoute: Route?
    /// 引导里选中的伙伴（含"暂不选择"的 nil）：只有收口页的「开始走路」才真正落库。
    @State private var selectedCompanion: Companion?
    @State private var showCompanionPicker = false
    @State private var isRequestingAuthorization = false

    private var stepCount: Int { Step.allCases.count }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                stepIndicator
                Group {
                    switch Step(rawValue: step) ?? .welcome {
                    case .welcome:
                        welcomeStep
                    case .healthAuthorization:
                        healthAuthorizationStep
                    case .routeSelection:
                        routeSelectionStep
                    case .companionSelection:
                        companionSelectionStep
                    case .ready:
                        readyStep
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if step > 0 {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { step -= 1 }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 17, weight: .semibold))
                        }
                        .accessibilityLabel("上一步")
                    }
                }
            }
        }
    }

    // MARK: - 步骤指示

    /// 步骤指示：让用户知道"还有几步"，避免中途放弃。
    private var stepIndicator: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(0..<stepCount, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? Color.themeAccent : Color.themeTrack)
                        .frame(width: index == step ? 20 : 8, height: 6)
                        .animation(.easeInOut(duration: 0.2), value: step)
                }
            }
            Text("第 \(step + 1) 步 / 共 \(stepCount) 步")
                .font(.themeCaption)
                .foregroundStyle(Color.themeSecondaryText)
        }
        .padding(.top, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("第 \(step + 1) 步，共 \(stepCount) 步")
    }

    // MARK: - Step 0: 欢迎

    private var welcomeStep: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "figure.walk")
                .font(.system(size: 72))
                .foregroundStyle(Color.themeAccent)
            VStack(spacing: 8) {
                Text("欢迎使用步里")
                    .font(.system(size: 28, weight: .bold))
                Text("把每天的步数，变成一场云旅行")
                    .font(.themeBody)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: { step = Step.healthAuthorization.rawValue }) {
                Text("开始")
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.themeAccentFill)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
            }
            .padding(.horizontal, 40)
            .padding(.bottom, 40)
        }
    }

    // MARK: - Step 1: 授权健康数据

    /// 先在引导里解释"为什么需要步数"，再由用户点击触发系统授权弹窗。
    private var healthAuthorizationStep: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "heart.text.square")
                .font(.system(size: 56))
                .foregroundStyle(Color.themeAccentText)
            Text("需要读取你的步数")
                .font(.themePageTitle)
            VStack(alignment: .leading, spacing: 10) {
                authorizationBullet(icon: "figure.walk", text: "只读取「步数」与「步行+跑步距离」")
                authorizationBullet(icon: "internaldrive", text: "数据只保存在这台设备上，不上传服务器")
                authorizationBullet(icon: "map", text: "行走距离会映射成线路上的前进里程")
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.themeCard)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
            .padding(.horizontal, 24)

            Spacer()

            Button {
                isRequestingAuthorization = true
                Task {
                    await onRequestHealthAuthorization()
                    isRequestingAuthorization = false
                    step = Step.routeSelection.rawValue
                }
            } label: {
                HStack(spacing: 8) {
                    if isRequestingAuthorization { ProgressView().tint(.white) }
                    Text(isRequestingAuthorization ? "正在读取…" : "授权并继续")
                        .font(.themeBody.weight(.semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.themeAccentFill)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
            }
            .disabled(isRequestingAuthorization)
            .padding(.horizontal, 40)

            Button(action: { step = Step.routeSelection.rawValue }) {
                Text("暂不授权，先看看")
                    .font(.themeBody)
                    // Button 标签里的 .secondary 会解析成半透明强调色（发蓝），必须显式指定次要文字色。
                    .foregroundStyle(Color.themeSecondaryText)
            }
            .padding(.bottom, 40)
        }
    }

    private func authorizationBullet(icon: String, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.themeAccentText)
                .frame(width: 24)
            Text(text)
                .font(.themeBody)
                .foregroundStyle(Color.themePrimaryText.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Step 2: 选择线路

    /// 线路库分组（与「选择线路」弹层共用同一套分组）：长线路的章节聚合在父线路卡片内并按章序排列。
    private var routeLibrary: RouteLibrary { RouteLibrary(routes: routes) }

    private var routeSelectionStep: some View {
        VStack(spacing: 16) {
            Text("选择一条线路")
                .font(.themePageTitle)
                .padding(.top, 20)
            // 副标题随选择变化：选中后就地算出这条线路"要走多久"，让用户在挑线路时
            // 就建立"步数 → 里程 → 天数"的换算感，而不是只看到一个孤立的公里数。
            Text(routeStepSubtitle)
                .font(.themeBody)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(routeLibrary.sections) { section in
                        VStack(alignment: .leading, spacing: 10) {
                            sectionLabel(section.difficulty)
                            ForEach(section.items) { item in
                                routeCard(item)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }

            Button(action: { step = Step.companionSelection.rawValue }) {
                Text("下一步")
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(selectedRoute != nil ? Color.themeAccentText : Color.gray.opacity(0.3))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
            }
            .disabled(selectedRoute == nil)
            .padding(.horizontal, 40)

            // 允许跳过：与首页"还没有选择线路"的空状态形成可解释的路径。
            Button(action: { step = Step.companionSelection.rawValue }) {
                Text("暂时跳过，稍后在线路页选择")
                    .font(.themeBody)
                    .foregroundStyle(Color.themeSecondaryText)
            }
            .padding(.bottom, 40)
        }
    }

    // MARK: - Step 3: 选择伙伴

    private var companionSelectionStep: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "pawprint.fill")
                .font(.system(size: 44))
                .foregroundStyle(Color.themeAccent)
            Text("选择同行伙伴（可选）")
                .font(.themePageTitle)
            Text("伙伴会和你走同一条线路，用进度激励你")
                .font(.themeBody)
                .foregroundStyle(.secondary)

            // 伙伴选择器自带 NavigationStack，用 sheet 呈现，避免嵌套导航栈。
            Button(action: { showCompanionPicker = true }) {
                Text("选择伙伴")
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.themeAccentFill)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
            }
            .padding(.horizontal, 40)
            .padding(.top, 8)

            // 两个出口都先进入收口页：让"选了谁 / 接下来做什么"在同一页交代清楚，
            // 而不是选完伙伴就消失、把用户直接丢到首页。
            Button(action: {
                selectedCompanion = nil
                withAnimation(.easeInOut(duration: 0.2)) { step = Step.ready.rawValue }
            }) {
                Text("暂不选择，直接开始")
                    .font(.themeBody)
                    .foregroundStyle(Color.themeSecondaryText)
            }
            Spacer()
        }
        .padding(.bottom, 40)
        .sheet(isPresented: $showCompanionPicker) {
            CompanionPickerSheet(
                yesterdaySteps: yesterdaySteps,
                onSelect: { companion in
                    showCompanionPicker = false
                    selectedCompanion = companion
                    withAnimation(.easeInOut(duration: 0.2)) { step = Step.ready.rawValue }
                },
                onCancel: { showCompanionPicker = false }
            )
            .appAppearance()
        }
    }

    private func sectionLabel(_ difficulty: RouteDifficulty) -> some View {
        HStack(spacing: 6) {
            Text(difficulty.symbol)
            Text(difficulty.title)
        }
        .font(.themeFootnote.weight(.semibold))
        .foregroundStyle(Color.themeSecondaryText)
    }

    /// 一张卡片 = 一条线路：长线路的章节作为卡内按序的子行，避免同一条线路被拆散在多张卡里。
    private func routeCard(_ item: RouteLibrary.Item) -> some View {
        VStack(spacing: 0) {
            routeCardRow(item.route, isChapter: false, chapterCount: item.chapters.count)
            ForEach(item.chapters) { chapter in
                Divider()
                    .background(Color.themeTrack)
                    .padding(.leading, 52)
                routeCardRow(chapter, isChapter: true, chapterCount: 0)
            }
        }
        .background(Color.themeSubtleFill)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
    }

    private func routeCardRow(_ route: Route, isChapter: Bool, chapterCount: Int) -> some View {
        let isSelected = selectedRoute?.id == route.id

        return Button(action: { selectedRoute = route }) {
            HStack(spacing: 12) {
                if isChapter {
                    chapterBadge(route)
                } else {
                    Text(route.emoji)
                        .font(.system(size: 28))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(isChapter ? route.chapterTitle : route.name)
                        .font(isChapter ? .themeBody.weight(.semibold) : .themeSectionTitle)
                        .foregroundStyle(Color.themePrimaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(caption(for: route, isChapter: isChapter, chapterCount: chapterCount))
                        .font(.themeFootnote)
                        .foregroundStyle(Color.themeSecondaryText)
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.themeAccent)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, isChapter ? 10 : 14)
            .padding(.leading, isChapter ? 10 : 0)
            .background(isSelected ? Color.themeAccent.opacity(0.1) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func caption(for route: Route, isChapter: Bool, chapterCount: Int) -> String {
        if isChapter {
            return "\(Formatters.kilometers(route.totalDistance)) km\(estimateSuffix(route))"
        }
        if chapterCount > 0 {
            return "全线 \(Formatters.kilometers(route.totalDistance)) km · 共 \(chapterCount) 章\(estimateSuffix(route))"
        }
        return "\(Formatters.kilometers(route.totalDistance)) km · \(route.difficulty.title)\(estimateSuffix(route))"
    }

    private func chapterBadge(_ route: Route) -> some View {
        Text(route.chapterInfo.map { "第\($0.index)章" } ?? "章节")
            .font(.themeCaption.weight(.semibold))
            .foregroundStyle(Color.themeAccentText)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.themeAccent.opacity(0.12))
            .clipShape(Capsule())
    }

    // MARK: - 预计天数（换算示例）

    /// 「约 N 天」的估算基准：近 7 天日均距离 → 昨日步数 → 6,000 步/天（口径见 CompletionEstimator）。
    private var dailyDistanceBasis: CompletionEstimator.DailyDistanceBasis {
        CompletionEstimator.dailyDistanceBasis(
            averageDailyDistance: averageDailyDistance,
            yesterdaySteps: yesterdaySteps
        )
    }

    /// 估算依据文案：数据来源不同措辞不同，兜底值必须写明"按 6,000 步/天"。
    private var basisText: String {
        switch dailyDistanceBasis.source {
        case .average7Days:
            return "按你的日均 \(Formatters.kilometers(dailyDistanceBasis.meters)) km 估算"
        case .yesterdaySteps:
            return "按你昨天 \(Formatters.steps(yesterdaySteps ?? 0)) 步估算"
        case .fallback:
            return "按 6,000 步/天 ≈ \(Formatters.kilometers(dailyDistanceBasis.meters)) km 估算"
        }
    }

    /// 第 3 步副标题：未选中时说明估算依据，选中后就地给出这条线路要走多久。
    private var routeStepSubtitle: String {
        guard let route = selectedRoute else {
            return "\(basisText)，每条线路都标了预计走完的天数"
        }
        let caption = CompletionEstimator.caption(
            remainingDistance: route.totalDistance,
            basis: dailyDistanceBasis
        )
        let note = dailyDistanceBasis.source == .average7Days ? "" : "（\(basisText)）"
        let name = route.chapterInfo == nil ? route.name : route.chapterTitle
        return "「\(name)」\(Formatters.kilometers(route.totalDistance)) km · \(caption ?? "—")\(note)"
    }

    /// 卡片尾部的「 · 约 N 天」：无法估算时不追加，避免出现悬空分隔符。
    private func estimateSuffix(_ route: Route) -> String {
        guard let caption = CompletionEstimator.caption(
            remainingDistance: route.totalDistance,
            basis: dailyDistanceBasis
        ) else { return "" }
        return " · \(caption)"
    }

    // MARK: - Step 4: 收口（一切就绪）

    /// 收口页：把这次的选择复述一遍 + 说明接下来做什么，主按钮才真正交棒给首页。
    /// 没有这一步时，选完伙伴引导直接消失，用户既不知道"刚才的选择生效了吗"，
    /// 也不知道"接下来要怎么才能看到进度"。
    private var readyStep: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 8)
            Image(systemName: "flag.checkered")
                .font(.system(size: 44))
                .foregroundStyle(Color.themeAccent)
            VStack(spacing: 6) {
                Text("一切就绪")
                    .font(.themePageTitle)
                Text("接下来只需要走路，进度会自动前进")
                    .font(.themeBody)
                    .foregroundStyle(.secondary)
            }

            readySummaryCard
                .padding(.horizontal, 24)

            VStack(alignment: .leading, spacing: 10) {
                readyBullet(icon: "figure.walk", text: "带着手机走路，步数与步行距离会自动记录")
                readyBullet(icon: "house.fill", text: "回到首页看进度前进，下拉可以手动刷新")
                readyBullet(icon: "map.fill", text: "在「线路」页换线路，在「伙伴」页调整伙伴")
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.themeCard)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
            .padding(.horizontal, 24)

            // 首次安装只统计安装之后的数据：写在收口页，避免用户第二天发现"里程比想象中少"。
            Text("只统计安装之后的运动数据，之前的步数不会计入线路。")
                .font(.themeCaption)
                .foregroundStyle(Color.themeSecondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)

            Spacer()

            Button(action: { onComplete(selectedRoute, selectedCompanion) }) {
                Text(selectedRoute == nil ? "先开始，稍后选线路" : "开始走路")
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.themeAccentFill)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
            }
            .padding(.horizontal, 40)

            // 跳过选线路的用户在这里还能补选，而不是只能回首页面对空状态。
            if selectedRoute == nil {
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) { step = Step.routeSelection.rawValue }
                }) {
                    Text("先去选一条线路")
                        .font(.themeBody)
                        .foregroundStyle(Color.themeSecondaryText)
                }
            }
        }
        .padding(.bottom, 40)
    }

    /// 收口页的选择摘要：一行线路、一行伙伴，让用户确认"刚才选的东西生效了"。
    private var readySummaryCard: some View {
        VStack(spacing: 0) {
            readySummaryRow(
                emoji: selectedRoute?.emoji ?? "🗺️",
                title: selectedRoute.map { $0.chapterInfo == nil ? $0.name : $0.chapterTitle } ?? "还没有选择线路",
                detail: selectedRoute.map { "全长 \(Formatters.kilometers($0.totalDistance)) km" } ?? "稍后在线路页选择"
            )
            Divider()
                .background(Color.themeTrack)
                .padding(.leading, 46)
            readySummaryRow(
                emoji: selectedCompanion?.type.emoji ?? "🐾",
                title: selectedCompanion?.name ?? "还没有选择伙伴",
                detail: companionDetailText
            )
        }
        .background(Color.themeSubtleFill)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
    }

    /// 伙伴那行的说明：固定节奏给每日强度，影子模式说明"走你昨天的步数"。
    private var companionDetailText: String {
        guard let companion = selectedCompanion else { return "可稍后在「伙伴」页添加" }
        switch companion.mode {
        case .fixed:
            return "每日 \(Formatters.steps(companion.dailySteps)) 步"
        case .shadow:
            return "每天走你昨天的步数"
        }
    }

    private func readySummaryRow(emoji: String, title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Text(emoji)
                .font(.system(size: 22))
                .frame(width: 34, height: 34)
                .background(Color.themeCard)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.themeBody.weight(.semibold))
                    .foregroundStyle(Color.themePrimaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(detail)
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private func readyBullet(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.themeAccentText)
                .frame(width: 22)
            Text(text)
                .font(.themeBody)
                .foregroundStyle(Color.themePrimaryText.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
