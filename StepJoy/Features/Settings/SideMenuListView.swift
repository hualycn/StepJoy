//
//  SideMenuListView.swift
//  StepJoy
//
//  职责：菜单列表页（sheet 展示），包含功能说明 / 关于 / 设置入口。
//  依赖：SideMenuSheet、Theme。
//  被谁使用：RootTabView。
//

import SwiftUI

struct SideMenuListView: View {
    let onSelectSheet: (SideMenuSheet) -> Void
    let onOpenSettings: () -> Void
    let onDismiss: () -> Void


    var body: some View {
        NavigationStack {
            List {
                // 设置放第一组：它是这个菜单里最高频的入口。
                Section {
                    Button(action: onOpenSettings) {
                        menuRow(icon: "gearshape", title: "设置", subtitle: "每日目标 / 通知 / 数据与隐私")
                    }
                    .accessibilityIdentifier("menu.settings")
                }

                Section {
                    Button(action: { onSelectSheet(.journey) }) {
                        menuRow(icon: "chart.bar.fill", title: "我的旅程", subtitle: "累计里程 / 点亮节点 / 伙伴战绩")
                    }
                }

                // 支持类内容：帮助、反馈、隐私政策——都是"有疑问时才会点"，放一组。
                Section {
                    Button(action: { onSelectSheet(.help) }) {
                        menuRow(icon: "questionmark.circle", title: "使用帮助", subtitle: "常见问题与使用说明")
                    }
                    Button(action: { onSelectSheet(.feedback) }) {
                        menuRow(icon: "envelope", title: "反馈与联系", subtitle: "问题与建议的联系方式")
                    }
                    Button(action: { onSelectSheet(.privacy) }) {
                        menuRow(icon: "hand.raised", title: "隐私政策", subtitle: "数据存在哪、怎么用")
                    }
                    .accessibilityIdentifier("menu.privacy")
                }

                Section {
                    Button(action: { onSelectSheet(.features) }) {
                        menuRow(icon: "list.bullet.rectangle.portrait", title: "功能说明", subtitle: "了解「步里」能做什么")
                    }
                    Button(action: { onSelectSheet(.widgets) }) {
                        menuRow(icon: "square.grid.2x2", title: "组件说明", subtitle: "桌面与锁屏组件怎么用、能看什么")
                    }
                    Button(action: { onSelectSheet(.about) }) {
                        menuRow(icon: "info.circle", title: "关于", subtitle: "版本与产品信息")
                    }
                }
            }
            .listStyle(.insetGrouped)
            // 菜单页统一白底：整页（含行与分隔）就是白色，不再出现"淡橙底 + 白卡"的两层底色。
            .scrollContentBackground(.hidden)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            // 用 themeCard 而不是 Color.white：浅色下就是白色，深色下自动落到深色面板，不会白底白字。
            .background(Color.themeCard)
            .navigationTitle("菜单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .pagePinnedAction) {
                    Button(action: onDismiss) {
                        Label("完成", systemImage: "checkmark")
                    }
                    .accessibilityLabel("完成")
                    .tint(Color.themeAccentText)
                }
            }
        }
    }

    private func menuRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.themeAccentText)
                .frame(width: 30, height: 30)
                .background(Color.themeAccent.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.themeSectionTitle.weight(.medium))
                    // Button 标签里的文字默认取强调色（系统蓝），必须显式指定，否则菜单标题会蓝成一片。
                    .foregroundStyle(Color.themePrimaryText)
                Text(subtitle)
                    .font(.themeFootnote)
                    // 同上：Button 标签里的 .secondary 会解析成"强调色的一半"（发蓝），
                    // 说明文字必须显式取主题次要文字色。
                    .foregroundStyle(Color.themeSecondaryText)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.themeTertiaryText)
        }
        .padding(.vertical, 4)
    }
}
