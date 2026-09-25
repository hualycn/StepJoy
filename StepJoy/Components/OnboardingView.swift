//
//  OnboardingView.swift
//  StepJoy
//
//  职责：首次启动的功能向导（分页引导 + 跳过/下一步/开始按钮），让新用户快速了解核心玩法。
//       所有文字均显式指定主题色（Theme 为固定浅色值，避免暗色模式下系统默认色不可见）。
//  依赖：Theme。
//  被谁使用：MainScreen（首次安装后首次进入主页时以 sheet 呈现，完成后记录标记不再显示）。
//

import SwiftUI

/// 单页向导内容。
private struct OnboardingPage: Identifiable {
    let icon: String
    let title: String
    let detail: String
    var id: String { title }

    static let pages: [OnboardingPage] = [
        OnboardingPage(
            icon: "figure.walk",
            title: "记录你的脚步",
            detail: "从「健康」App 读取每日步数与步行距离，全程本地计算，无需注册登录，数据绝不上传。"
        ),
        OnboardingPage(
            icon: "map",
            title: "走路变成云旅行",
            detail: "累计里程会映射到真实线路：徽杭古道、漓江、北京三环……走得越多，在线路上前进得越远。"
        ),
        OnboardingPage(
            icon: "mappin.and.ellipse",
            title: "沿途点亮节点",
            detail: "每抵达一个节点都会打卡庆祝；地图上实时显示你的虚拟位置与下一目标，进度一目了然。"
        ),
        OnboardingPage(
            icon: "arrow.triangle.swap",
            title: "多条线路随时切换",
            detail: "点击顶部线路名即可切换，每条线路独立保存进度；打开 App 或下拉页面即自动同步最新步数。"
        ),
    ]
}

struct OnboardingView: View {
    /// 完成向导回调（点击「开始使用」或「跳过」时触发）。
    let onFinish: () -> Void

    @State private var page = 0

    private var isLastPage: Bool { page == OnboardingPage.pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            header

            TabView(selection: $page) {
                ForEach(Array(OnboardingPage.pages.enumerated()), id: \.element.id) { index, item in
                    pageView(item)
                        .padding(.horizontal, 28)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            startButton
                .padding(.horizontal, 28)
                .padding(.top, 8)
                .padding(.bottom, 24)
        }
        .background(Theme.Colors.background.ignoresSafeArea())
    }

    // MARK: 顶部：品牌 + 跳过

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("趣步")
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(Theme.Colors.accent)
                }
                Text("把每天的走路变成一场云旅行")
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.inkSoft)
            }

            Spacer(minLength: 12)

            Button("跳过") { onFinish() }
                .font(.subheadline)
                .foregroundStyle(Theme.Colors.inkSoft)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Theme.Colors.track)
                .clipShape(Capsule())
                .accessibilityLabel("跳过功能向导")
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
    }

    // MARK: 单页内容：图标 + 标题 + 说明

    private func pageView(_ item: OnboardingPage) -> some View {
        VStack(spacing: 20) {
            ZStack {
                RoundedRectangle(cornerRadius: 28)
                    .fill(Theme.Colors.accent.opacity(0.12))
                    .frame(width: 108, height: 108)
                Image(systemName: item.icon)
                    .font(.system(size: 44, weight: .medium))
                    .foregroundStyle(Theme.Colors.accent)
            }
            .padding(.top, 24)

            Text(item.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)

            Text(item.detail)
                .font(.system(size: 15))
                .foregroundStyle(Theme.Colors.ink.opacity(0.75))
                .multilineTextAlignment(.center)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 底部主按钮

    private var startButton: some View {
        Button {
            if isLastPage {
                onFinish()
            } else {
                withAnimation(.easeInOut(duration: 0.25)) { page += 1 }
            }
        } label: {
            Text(isLastPage ? "开始使用" : "下一步")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(Theme.Colors.accent)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    OnboardingView(onFinish: {})
}
