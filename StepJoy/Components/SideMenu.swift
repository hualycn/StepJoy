//
//  SideMenu.swift
//  StepJoy
//
//  职责：主页向右滑动（左抽屉）显示的二级菜单。菜单项：功能说明 / 数据与隐私 / 关于，
//       点击后在 sheet 中呈现对应内容页。
//  依赖：Theme。
//  被谁使用：MainScreen。
//

import SwiftUI

/// 二级菜单中可打开的内容页。
enum SideMenuSheet: String, Identifiable {
    case features
    case privacy
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .features: return "功能说明"
        case .privacy: return "数据与隐私"
        case .about: return "关于"
        }
    }
}

/// 应用版本信息（与 About 页共用）。
enum AppInfo {
    static var version: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "v\(version) (\(build))"
    }
}

// MARK: - 菜单面板

/// 菜单条目数据。
private struct MenuEntry: Identifiable {
    let icon: String
    let title: String
    let subtitle: String
    let sheet: SideMenuSheet

    var id: SideMenuSheet { sheet }
}

/// 侧边菜单面板（左抽屉）。由 MainScreen 放置在 ZStack 底层，主内容向右平移时露出。
struct SideMenuView: View {
    let width: CGFloat
    let onClose: () -> Void
    let onSelect: (SideMenuSheet) -> Void

    private let items: [MenuEntry] = [
        MenuEntry(icon: "list.bullet.rectangle.portrait", title: "功能说明", subtitle: "了解 StepJoy 能做什么", sheet: .features),
        MenuEntry(icon: "lock.shield", title: "数据与隐私", subtitle: "健康数据的读取与存储", sheet: .privacy),
        MenuEntry(icon: "info.circle", title: "关于", subtitle: "版本与产品信息", sheet: .about),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            VStack(spacing: 8) {
                ForEach(items) { item in
                    menuRow(icon: item.icon, title: item.title, subtitle: item.subtitle) {
                        onSelect(item.sheet)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)

            Spacer(minLength: 24)

            footer
                .padding(.bottom, 36)
        }
        .frame(width: width, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(Theme.Colors.panel.ignoresSafeArea())
        .shadow(color: .black.opacity(0.08), radius: 14, x: 4, y: 0)
    }

    // MARK: 头部（Logo + 标题 + 关闭按钮）

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Theme.Colors.accent.opacity(0.12))
                    .frame(width: 48, height: 48)
                Image(systemName: "figure.walk")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Theme.Colors.accent)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("StepJoy")
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(Theme.Colors.accent)
                    Text("趣步")
                        .font(.footnote)
                        .foregroundStyle(Theme.Colors.inkSoft)
                }
                Text("把每天的走路变成一场云旅行")
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.inkSoft)
            }

            Spacer(minLength: 0)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.Colors.inkSoft)
                    .frame(width: 30, height: 30)
                    .background(Theme.Colors.track)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭菜单")
        }
        .padding(.horizontal, 18)
        .padding(.top, 24)
        .padding(.bottom, 22)
    }

    // MARK: 菜单行

    private func menuRow(
        icon: String,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.Colors.accent)
                    .frame(width: 34, height: 34)
                    .background(Theme.Colors.accent.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.Colors.ink)
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Colors.inkSoft)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.Colors.inkSoft.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
            .background(Theme.Colors.track.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
        }
        .buttonStyle(.plain)
    }

    // MARK: 底部

    private var footer: some View {
        VStack(spacing: 5) {
            Text("本地 · 数据不上传")
                .font(.caption2.weight(.medium))
                .foregroundStyle(Theme.Colors.inkSoft)
            Text("StepJoy \(AppInfo.version)")
                .font(.caption2)
                .foregroundStyle(Theme.Colors.inkSoft.opacity(0.75))
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 内容页（sheet）

/// 菜单项点击后呈现的内容页：NavigationStack 包装，提供“完成”关闭。
struct SideMenuSheetView: View {
    let sheet: SideMenuSheet
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch sheet {
                    case .features:
                        FeatureGuideContent()
                    case .privacy:
                        PrivacyContent()
                    case .about:
                        AboutContent()
                    }
                }
                .padding(20)
            }
            .navigationTitle(sheet.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// 内容页通用条目：图标 + 标题 + 说明。
private struct InfoRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.Colors.accent)
                .frame(width: 34, height: 34)
                .background(Theme.Colors.accent.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.Colors.ink)
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.Colors.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(3)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Theme.Colors.panel)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }
}

/// 内容页通用条目数据。
private struct InfoEntry: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let detail: String
}

// MARK: - 功能说明

private struct FeatureGuideContent: View {
    private let features: [InfoEntry] = [
        InfoEntry(icon: "figure.walk", title: "步数记录", detail: "从「健康」读取步数与步行距离，自动累计今日与安装以来的运动数据。"),
        InfoEntry(icon: "map", title: "云旅行线路", detail: "把走过的里程映射到内置线路（如大运河、长城等），实时显示你在线路上的位置。"),
        InfoEntry(icon: "mappin.and.ellipse", title: "线路节点", detail: "每条线路按节点分段，已到达、进行中、未到达三种状态一目了然。"),
        InfoEntry(icon: "arrow.triangle.swap", title: "多条线路", detail: "随时切换线路，每条线路独立保存进度，互不影响。"),
        InfoEntry(icon: "arrow.clockwise", title: "自动同步", detail: "打开 App、回到前台或下拉刷新时，自动同步最新健康数据。"),
        InfoEntry(icon: "party.popper", title: "节点庆祝", detail: "抵达节点或路段推进时，弹出庆祝动画为你加油。"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("StepJoy 把每天的走路变成一场「云旅行」：走得越多，线路上的位置就越靠前。")
                .font(.system(size: 13))
                .foregroundStyle(Theme.Colors.inkSoft)
                .lineSpacing(3)
                .padding(.bottom, 6)

            ForEach(features) { feature in
                InfoRow(icon: feature.icon, title: feature.title, detail: feature.detail)
            }
        }
    }
}

// MARK: - 数据与隐私

private struct PrivacyContent: View {
    private let rows: [InfoEntry] = [
        InfoEntry(icon: "eye", title: "读取范围", detail: "仅读取「步数」与「步行+跑步距离」两类数据，不触碰其他健康信息。"),
        InfoEntry(icon: "internaldrive", title: "本地存储", detail: "线路进度与应用设置仅保存在本机，无账号、无后端。"),
        InfoEntry(icon: "hand.raised", title: "绝不上传", detail: "健康数据不出设备，删除 App 即清除全部数据。"),
        InfoEntry(icon: "gearshape", title: "权限管理", detail: "可随时在 系统设置 → 隐私与安全性 → 健康 → StepJoy 中开启或关闭授权。"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("StepJoy 以隐私为底线：单机运行、无账号体系，你的运动数据只属于你自己。")
                .font(.system(size: 13))
                .foregroundStyle(Theme.Colors.inkSoft)
                .lineSpacing(3)
                .padding(.bottom, 6)

            ForEach(rows) { row in
                InfoRow(icon: row.icon, title: row.title, detail: row.detail)
            }
        }
    }
}

// MARK: - 关于

private struct AboutContent: View {
    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 22)
                    .fill(Theme.Colors.accent.opacity(0.12))
                    .frame(width: 84, height: 84)
                Image(systemName: "figure.walk")
                    .font(.system(size: 38, weight: .medium))
                    .foregroundStyle(Theme.Colors.accent)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)

            VStack(spacing: 5) {
                HStack(spacing: 8) {
                    Text("StepJoy")
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(Theme.Colors.accent)
                    Text("趣步")
                        .font(.subheadline)
                        .foregroundStyle(Theme.Colors.inkSoft)
                }
                Text("版本 \(AppInfo.version)")
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.inkSoft)
            }
            .frame(maxWidth: .infinity)

            Text("StepJoy（趣步）是一款把日常行走映射为现实线路「云旅行」的运动可视化应用——走一步，就近一点，让每天的走路都有前进的方向。")
                .font(.system(size: 14))
                .foregroundStyle(Theme.Colors.ink.opacity(0.8))
                .lineSpacing(5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Theme.Colors.panel)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))

            InfoRow(
                icon: "hand.raised",
                title: "隐私优先",
                detail: "单机、本地、无账号，健康数据绝不上传。"
            )

            Spacer(minLength: 12)

            Text("© 2026 StepJoy")
                .font(.caption2)
                .foregroundStyle(Theme.Colors.inkSoft.opacity(0.7))
                .frame(maxWidth: .infinity)
        }
    }
}

#Preview {
    ZStack(alignment: .topLeading) {
        Theme.Colors.background.ignoresSafeArea()
        SideMenuView(width: 300, onClose: {}, onSelect: { _ in })
    }
}
