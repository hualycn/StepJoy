//
//  WidgetGuideContent.swift
//  StepJoy
//
//  职责：菜单「组件说明」内容页——用配图与条目讲清六个组件各自能看什么、怎么添加，
//       并提供「锁屏隐藏具体步数」的隐私开关。
//  依赖：SideMenu（InfoRow/InfoEntry）、WidgetPreferences、WidgetKit、Theme。
//  被谁使用：SideMenuSheetView（菜单 → 组件说明）。
//
//  隐私取向：锁屏组件默认显示具体步数，但给用户一个一键隐藏的开关；
//  开关写在 App Group 里，组件下一次取时间线时立刻生效。
//

import SwiftUI
import WidgetKit

struct WidgetGuideContent: View {
    /// 锁屏是否隐藏具体步数（默认 false：显示步数）。
    @State private var hideLockScreenSteps = WidgetPreferences.hideLockScreenSteps()

    private let widgets: [InfoEntry] = [
        InfoEntry(
            icon: "figure.walk",
            title: "今日步数 · 小 / 中 / 锁屏",
            detail: "今天走了多少、离目标还差多少；达标后进度环转绿。锁屏有圆形、矩形、行内三种尺寸。"
        ),
        InfoEntry(
            icon: "map",
            title: "在路上 · 中 / 大",
            detail: "线路名、整体完成度与当前路段（上一站 → 下一站）；大号还会给出节点时间线、今日小结与伙伴位置。"
        ),
        InfoEntry(
            icon: "pawprint.fill",
            title: "伙伴差距 · 小 / 中",
            detail: "阿步在你前面还是后面、差多少，以及它今天想对你说的一句话。中号带双方位置对比条。"
        ),
        InfoEntry(
            icon: "mappin.and.ellipse",
            title: "下一站 · 小",
            detail: "只回答一件事：离下一站还有多远。适合桌面位置不多、只想看下一步的时候。"
        ),
        InfoEntry(
            icon: "chart.bar.fill",
            title: "近 7 天 · 中",
            detail: "这一周每天走了多少，柱上直接标出数字；点右上角可在步数与距离之间切换。"
        ),
        InfoEntry(
            icon: "arrow.triangle.swap",
            title: "换条线路走 · 中",
            detail: "当前线路与候选线路的完成度，点一下直接打开线路库。每条线路的进度各自独立保存。"
        ),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("不用打开 App，桌面上就能看到「今天走了多少」和「走到哪一段了」。组件显示的是最近一次同步的结果，点一下即可回到 App。")
                .font(.themeBody)
                .foregroundStyle(Theme.Colors.inkSoft)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            guideImage(
                "WidgetGuideHome",
                caption: "首页桌面：小号（今日步数 / 下一站）、中号（今日步数 / 在路上 / 伙伴差距）与大号（在路上）"
            )

            VStack(alignment: .leading, spacing: 10) {
                Text("六个组件分别能看什么")
                    .font(.themeSectionTitle)
                    .foregroundStyle(Theme.Colors.ink)
                ForEach(widgets) { entry in
                    InfoRow(icon: entry.icon, title: entry.title, detail: entry.detail)
                }
            }

            guideImage(
                "WidgetGuideLockScreen",
                caption: "锁屏组件：行内一句、矩形一块、圆形一个，只保留最需要的一个数字"
            )

            addStepsSection

            lockScreenPrivacySection

            Text("组件数据来自本机，不会上传。步数与距离仍只在你的设备上读取和计算；系统同步健康数据有延迟时，组件上的数字可能比手机上看到的稍慢一些。")
                .font(.themeCaption)
                .foregroundStyle(Theme.Colors.inkFaint)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: hideLockScreenSteps) { _, newValue in
            WidgetPreferences.setHideLockScreenSteps(newValue)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: - 配图

    private func guideImage(_ name: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(name)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.option)
                        .stroke(Theme.Colors.track, lineWidth: 1)
                )
                .accessibilityLabel(caption)

            Text(caption)
                .font(.themeCaption)
                .foregroundStyle(Theme.Colors.inkFaint)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - 添加步骤

    private var addStepsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("怎么把组件放到桌面")
                .font(.themeSectionTitle)
                .foregroundStyle(Theme.Colors.ink)

            guideImage("WidgetGuideAdd", caption: "桌面与锁屏：长按空白处 → 左上角「+」→ 搜索「步里」")

            VStack(alignment: .leading, spacing: 8) {
                stepRow(index: 1, text: "长按桌面空白处，轻点左上角的「+」。")
                stepRow(index: 2, text: "搜索「步里」，选一个组件与尺寸，再点「添加小组件」。")
                stepRow(index: 3, text: "锁屏组件：长按锁屏 → 「自定」→ 选择「锁屏」→ 在时间下方添加小组件。")
                stepRow(index: 4, text: "刚安装还没打开过 App 时，组件会提示「打开步里同步一次」，打开一次就有数据了。")
            }
        }
    }

    private func stepRow(index: Int, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(index)")
                .font(.themeCaption.weight(.bold))
                .foregroundStyle(Theme.Colors.accentText)
                .frame(width: 20, height: 20)
                .background(Theme.Colors.accent.opacity(0.14))
                .clipShape(Circle())
            Text(text)
                .font(.themeBody)
                .foregroundStyle(Theme.Colors.inkSoft)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    // MARK: - 锁屏隐私开关

    private var lockScreenPrivacySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $hideLockScreenSteps) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("锁屏隐藏具体步数")
                        .font(.themeSectionTitle)
                        .foregroundStyle(Theme.Colors.ink)
                    Text("开启后锁屏只显示目标达成率与状态，不显示今天走了多少步")
                        .font(.themeFootnote)
                        .foregroundStyle(Theme.Colors.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Color.themeAccentFill)

            Text("桌面组件不受这个开关影响。")
                .font(.themeCaption)
                .foregroundStyle(Theme.Colors.inkFaint)
        }
        .padding(14)
        .background(Theme.Colors.panel)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }
}
