//
//  OnboardingFlow.swift
//  StepJoy
//
//  职责：首次启动 4 步引导（欢迎 → 授权健康数据 → 选择线路 → 选择伙伴），全屏展示。
//       授权放在引导内由用户主动触发，避免系统弹窗盖在欢迎页上；
//       线路选择允许跳过，并提供步骤指示与返回上一步。
//  依赖：Route、RouteLibrary（线路分组）、Companion、CompanionPickerSheet。
//  被谁使用：RootTabView。
//

import SwiftUI

struct OnboardingFlow: View {
    let routes: [Route]
    /// 用户昨天步数：影子模式的选择门槛（nil / 0 表示没有昨天的原始记录，不可选）。
    let yesterdaySteps: Int?
    /// 由引导页主动触发健康数据授权（内部会请求 HealthKit 授权并同步）。
    let onRequestHealthAuthorization: () async -> Void
    /// 引导结束：回传用户选择的线路与伙伴（都可能为 nil，表示跳过）。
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
    }

    @State private var step: Int = Step.welcome.rawValue
    @State private var selectedRoute: Route?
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
            Text("你的步数会映射到这条线路上")
                .font(.themeBody)
                .foregroundStyle(.secondary)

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

            Button(action: { onComplete(selectedRoute, nil) }) {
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
                    onComplete(selectedRoute, companion)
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
            return "\(Formatters.kilometers(route.totalDistance)) km"
        }
        if chapterCount > 0 {
            return "全线 \(Formatters.kilometers(route.totalDistance)) km · 共 \(chapterCount) 章"
        }
        return "\(Formatters.kilometers(route.totalDistance)) km · \(route.difficulty.title)"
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
}
