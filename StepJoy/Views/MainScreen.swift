//
//  MainScreen.swift
//  StepJoy
//
//  职责：主界面。扁平但有层次：米灰背景上浮白色圆角卡片 + 极淡投影。
//       进度环为视觉焦点（裸放背景）；今日数据 / 当前路段 / 节点列表各为一张白卡。
//       无描边、无重阴影，单一主色（绿）。
//  依赖：MainViewModel、Theme、Formatters、各组件。
//  被谁使用：ContentView。
//

import SwiftUI
import UIKit

struct MainScreen: View {
    let viewModel: MainViewModel
    @State private var showRoutePicker = false
    @State private var showFullScreenMap = false
    @State private var isMenuOpen = false
    @State private var menuDragOffset: CGFloat = 0
    @State private var activeMenuSheet: SideMenuSheet?
    /// 功能向导标记：仅首次安装后首次进入时弹出（UserDefaults 持久化）。
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showOnboarding = false
    /// 累计数据说明弹窗。
    @State private var showLifetimeInfo = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    /// 二级菜单宽度：小屏取屏宽 78%，上限 320pt。
    private var menuWidth: CGFloat {
        min(UIScreen.main.bounds.width * 0.78, 320)
    }

    /// 菜单开合动画。
    private var menuAnimation: Animation {
        .spring(response: 0.34, dampingFraction: 0.85)
    }

    /// 主内容当前位移：关闭为 0，打开为 menuWidth，拖动时跟随手指并夹在 [0, menuWidth]。
    private var menuOffset: CGFloat {
        let base: CGFloat = isMenuOpen ? menuWidth : 0
        return min(max(base + menuDragOffset, 0), menuWidth)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // 二级菜单（底层，随主内容平移从左侧露出）
            SideMenuView(
                width: menuWidth,
                onClose: { closeMenu() },
                onSelect: { sheet in
                    closeMenu()
                    activeMenuSheet = sheet
                }
            )
            .offset(x: menuOffset - menuWidth)

            mainBody
                .offset(x: menuOffset)
                .simultaneousGesture(menuDragGesture)

            // 菜单打开时的遮罩：只盖主内容区域，点击或左滑均可关闭
            if menuOffset > 0 {
                Color.black
                    .opacity(0.14 * (menuOffset / menuWidth))
                    .frame(width: UIScreen.main.bounds.width - menuOffset)
                    .frame(maxHeight: .infinity)
                    .offset(x: menuOffset)
                    .ignoresSafeArea()
                    .onTapGesture { closeMenu() }
                    .gesture(menuDragGesture)
            }
        }
        .sheet(item: $activeMenuSheet) { sheet in
            SideMenuSheetView(sheet: sheet)
        }
    }

    /// 主界面主体（滚动内容 + 庆祝横幅 + 数据加载与路由选择）。
    private var mainBody: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(spacing: 16) {
                    topBar
                        .padding(.bottom, 4)

                    if viewModel.authorizationDenied {
                        authorizationCard
                    }

                    if let model = viewModel.displayModel {
                        hero(model)
                            .padding(.vertical, 8)

                        mapCard(model)

                        todayCard(model)

                        segmentCard(model)

                        nodesCard(model)
                    } else if !viewModel.routes.isEmpty {
                        // 未选择线路：引导卡指向右上角入口。
                        selectRouteGuideCard
                    }

                    footNote
                        .padding(.top, 4)
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
            .refreshable {
                // 下拉页面触发一次 HealthKit 增量同步。
                await viewModel.syncFromHealth()
            }
            .background(Theme.Colors.background)

            if let node = viewModel.celebratedNode {
                CelebrationBanner(nodeName: node.name)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .animation(.spring(response: 0.35, dampingFraction: 0.7), value: viewModel.celebratedNode?.id)
                    .onAppear {
                        Task {
                            try? await Task.sleep(for: .seconds(1.8))
                            viewModel.clearCelebration()
                        }
                    }
            }
        }
        .task {
            await viewModel.loadAll()
            await viewModel.syncFromHealth()
            // 首次安装：主界面渲染完成后弹出功能向导，完成后记录标记不再显示。
            if !hasSeenOnboarding {
                try? await Task.sleep(for: .seconds(0.6))
                showOnboarding = true
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await viewModel.syncFromHealth() }
            }
        }
        .sheet(isPresented: $showOnboarding) {
            OnboardingView {
                hasSeenOnboarding = true
                showOnboarding = false
            }
            // 向导必须经「跳过 / 开始使用」关闭，确保标记一定写入。
            .interactiveDismissDisabled()
        }
        .sheet(isPresented: $showRoutePicker) {
            RoutePickerSheet(
                summaries: viewModel.routeSummaries,
                currentRouteID: viewModel.currentRoute?.id
            ) { route in
                // 先关闭选择页，再异步切换：切换前会把增量同步到旧线路。
                showRoutePicker = false
                Task { await viewModel.switchRoute(to: route) }
            }
        }
        .sheet(isPresented: $showFullScreenMap) {
            if let route = viewModel.currentRoute {
                RouteMapFullScreenView(
                    routeName: route.name,
                    totalDistance: route.totalDistance,
                    doneDistance: viewModel.currentProgress?.totalDistance ?? 0,
                    coordinates: viewModel.routeCoordinates,
                    nodeDistances: viewModel.routeNodeDistances,
                    nodes: viewModel.displayModel?.nodes ?? [],
                    virtualPosition: viewModel.virtualPosition
                )
            }
        }
    }

    // MARK: - 侧滑菜单手势

    /// 水平拖动手势：向右拖出菜单，向左收回；仅处理水平为主的拖动，避免干扰纵向滚动。
    private var menuDragGesture: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .local)
            .onChanged { value in
                let dx = value.translation.width
                guard abs(dx) > abs(value.translation.height) else { return }
                menuDragOffset = dx
            }
            .onEnded { value in
                let dx = value.translation.width
                let velocity = value.velocity.width
                withAnimation(menuAnimation) {
                    if isMenuOpen {
                        isMenuOpen = !(dx < -menuWidth * 0.22 || velocity < -400)
                    } else {
                        isMenuOpen = dx > menuWidth * 0.28 || velocity > 500
                    }
                    menuDragOffset = 0
                }
            }
    }

    private func openMenu() {
        withAnimation(menuAnimation) { isMenuOpen = true }
    }

    private func closeMenu() {
        withAnimation(menuAnimation) { isMenuOpen = false }
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                openMenu()
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.Colors.ink)
                    .frame(width: 34, height: 34)
                    .background(Theme.Colors.track)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("打开菜单")

            HStack(spacing: 4) {
                Text("趣步")
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(Theme.Colors.accent)
            }

            Spacer()

            if let route = viewModel.currentRoute {
                Button {
                    showRoutePicker = true
                } label: {
                    HStack(spacing: 5) {
                        Text(route.emoji)
                        Text(route.name)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10))
                    }
                    .font(.subheadline)
                    .foregroundStyle(Theme.Colors.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Theme.Colors.track)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            } else {
                // 首次使用未选线：右上角常驻高亮入口，引导用户主动选择线路。
                Button {
                    showRoutePicker = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "map")
                        Text("选择线路")
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.Colors.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Theme.Colors.accent.opacity(0.12))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("选择线路")
            }
        }
    }

    // MARK: - Hero 进度环（裸放背景，视觉焦点）

    /// 未选择线路时的引导卡：不提供点击入口，刻意指引用户去点右上角的「选择线路」按钮。
    private var selectRouteGuideCard: some View {
        card {
            VStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Theme.Colors.accent.opacity(0.12))
                        .frame(width: 72, height: 72)
                    Image(systemName: "map")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundStyle(Theme.Colors.accent)
                }

                Text("选择一条线路，开始云旅行")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.Colors.ink)

                Text("挑一条想走的线路，之后的每一步都会沿线前进。\n点击右上角的「选择线路」按钮开始。")
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.inkSoft)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    Image(systemName: "arrow.turn.up.right")
                        .font(.system(size: 12, weight: .semibold))
                    Text("右上角「选择线路」")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(Theme.Colors.accent)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Theme.Colors.accent.opacity(0.12))
                .clipShape(Capsule())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }

    private func hero(_ model: RouteProgressViewModel) -> some View {
        ProgressRing(
            overallPercent: model.overallPercent,
            completedMeters: model.totalDistance,
            totalMeters: viewModel.currentRoute?.totalDistance ?? 0
        )
        .frame(maxWidth: .infinity)
    }

    // MARK: - 线路地图卡（新增：线路折线 + 虚拟位置，数据与进度环同源）

    private func mapCard(_ model: RouteProgressViewModel) -> some View {
        MapRouteCard(
            routeID: viewModel.currentRoute?.id ?? UUID(),
            routeName: viewModel.currentRoute?.name ?? "",
            doneDistance: model.totalDistance,
            totalDistance: viewModel.currentRoute?.totalDistance ?? 0,
            coordinates: viewModel.routeCoordinates,
            nodeDistances: viewModel.routeNodeDistances,
            nodes: model.nodes,
            virtualPosition: viewModel.virtualPosition,
            onOpenFullScreen: { showFullScreenMap = true }
        )
    }

    // MARK: - 今日数据卡（今日大字 + 累计一行灰字）

    private func todayCard(_ model: RouteProgressViewModel) -> some View {
        card {
            VStack(spacing: 14) {
                HStack(alignment: .top, spacing: 0) {
                    totalStat(title: "累计步数", value: Formatters.steps(viewModel.lifetimeSteps), unit: "步")
                    Divider().frame(height: 36).padding(.horizontal, 8)
                    totalStat(title: "累计距离", value: Formatters.kilometers(viewModel.lifetimeDistance), unit: "km")
                }

                Divider()

                HStack(alignment: .top, spacing: 0) {
                    todaySubStat(title: "今日步数", value: Formatters.steps(model.todaySteps), unit: "步")
                    Divider().frame(height: 36).padding(.horizontal, 8)
                    todaySubStat(title: "今日距离", value: Formatters.kilometers(model.todayDistance), unit: "km")
                }
            }
            // 累计数据口径说明入口：点问号弹窗解释“安装以来的全部数据”。
            .overlay(alignment: .topTrailing) {
                Button {
                    showLifetimeInfo = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.Colors.inkSoft.opacity(0.8))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("累计数据说明")
                .alert("关于累计数据", isPresented: $showLifetimeInfo) {
                    Button("知道了", role: .cancel) {}
                } message: {
                    Text("累计步数与累计距离是你安装趣步以来的全部数据，为所有线路进度之和，与当前所选线路无关。")
                }
            }
        }
    }

    private func totalStat(title: String, value: String, unit: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.Colors.inkSoft)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(Theme.Colors.accent)
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(unit)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.Colors.inkSoft)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func todaySubStat(title: String, value: String, unit: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.Colors.inkSoft)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.Colors.ink)
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(unit)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.Colors.inkSoft)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 当前路段卡

    private func segmentCard(_ model: RouteProgressViewModel) -> some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("当前路段")

                HStack(alignment: .firstTextBaseline) {
                    HStack(spacing: 4) {
                        Text(model.prevName ?? "—")
                            .foregroundStyle(Theme.Colors.ink)
                        Text("→").foregroundStyle(Theme.Colors.inkSoft)
                        if let emoji = model.nextEmoji {
                            Text(emoji)
                        }
                        Text(model.nextName ?? "终点")
                            .fontWeight(.bold)
                            .foregroundStyle(Theme.Colors.accent)
                    }
                    .font(.title3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .layoutPriority(1)

                    Spacer(minLength: 8)

                    Text(remainingText(model))
                        .font(.footnote)
                        .foregroundStyle(Theme.Colors.inkSoft)
                        .lineLimit(1)
                        .fixedSize()
                }

                if let desc = model.nextDescription, !desc.isEmpty {
                    Text(desc)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.Colors.ink.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    SegmentBar(percent: model.segmentPercent)
                    Text("\(Formatters.percent(model.segmentPercent))%")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.Colors.accent)
                        .monospacedDigit()
                        .frame(width: 46, alignment: .trailing)
                }
            }
        }
    }

    // MARK: - 节点时间线卡（卡内独立滚动，自动定位到当前节点）

    private func nodesCard(_ model: RouteProgressViewModel) -> some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("线路节点")

                ScrollViewReader { proxy in
                    ScrollView {
                        NodeTimeline(nodes: model.nodes)
                            .padding(.trailing, 4)
                            .padding(.bottom, 4)
                    }
                    .frame(height: 280)
                    .scrollIndicators(.hidden)
                    .onAppear {
                        // 首次进入延迟一帧定位，确保节点视图已完成布局。
                        DispatchQueue.main.async {
                            proxy.scrollTo(currentNodeIndex(model), anchor: .center)
                        }
                    }
                    .onChange(of: currentNodeIndex(model)) { _, newIndex in
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo(newIndex, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    /// 当前进行中节点的行索引；无进行中（已走完全程）则定位到最后一个节点。
    /// 用索引而非节点 id：环线首尾为同一节点实体（id 相同），按 id 定位会滚到第一行。
    private func currentNodeIndex(_ model: RouteProgressViewModel) -> Int {
        guard !model.nodes.isEmpty else { return 0 }
        return model.nodes.firstIndex(where: { $0.status == .current }) ?? (model.nodes.count - 1)
    }

    private var footNote: some View {
        Text("本地 · 数据不上传")
            .font(.caption2)
            .foregroundStyle(Theme.Colors.inkSoft)
            .frame(maxWidth: .infinity)
    }

    // MARK: - 授权提示（主色浅底，不与白卡混同）

    private var authorizationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("未授权读取健康数据")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.Colors.ink)
            Text("健康权限的授权弹窗只会出现一次；若曾拒绝或关闭，系统不会再弹窗，请前往系统设置手动开启：设置 → 隐私与安全性 → 健康 → StepJoy。")
                .font(.footnote)
                .foregroundStyle(Theme.Colors.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("前往系统设置") {
                    Task {
                        // 用户尚未决定时仍可尝试弹窗授权；已拒绝/禁用则直接跳转系统设置。
                        let requested = await viewModel.requestAuthorizationAgain()
                        if !requested {
                            openSystemSettings()
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.Colors.accent)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Colors.accent.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    /// 打开系统设置中本 App 的权限页（含健康权限开关）。
    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }

    // MARK: - 白卡容器（层次来源：白 + 极淡投影）

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(Theme.Colors.panel)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.05), radius: 10, x: 0, y: 2)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.caption)
            .foregroundStyle(Theme.Colors.inkSoft)
            .kerning(1)
    }

    private func remainingText(_ model: RouteProgressViewModel) -> String {
        model.nextName == nil ? "已抵达 🎉" : "还差 \(Formatters.kilometersRounded(model.remaining)) km"
    }
}
