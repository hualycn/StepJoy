//
//  SideMenu.swift
//  StepJoy
//
//  职责：菜单相关的内容页与文案（我的旅程 / 使用帮助 / 反馈与联系 / 功能说明 / 数据与隐私 / 关于），
//       以及应用版本、联系邮箱等对外信息常量。
//       菜单列表本身在 SideMenuListView。
//  依赖：Theme、JourneySummaryView、UIKit（复制邮箱）。
//  被谁使用：RootTabView（SideMenuSheetView）。
//

import SwiftUI
import UIKit

/// 二级菜单中可打开的内容页。
enum SideMenuSheet: String, Identifiable {
    case journey
    case help
    case feedback
    case features
    case widgets
    case privacy
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .journey: return "我的旅程"
        case .help: return "使用帮助"
        case .feedback: return "反馈与联系"
        case .features: return "功能说明"
        case .widgets: return "组件说明"
        case .privacy: return "数据与隐私"
        case .about: return "关于"
        }
    }
}

/// 应用版本与对外联系方式（与 About / 使用帮助 / 反馈页共用）。
enum AppInfo {
    static var version: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "v\(version) (\(build))"
    }

    /// 开发者联系邮箱。
    static let supportEmail = "hualy@foxmail.com"

    /// 隐私政策在线地址（App Store 需要公开可访问的链接）。
    /// 留 nil 时「数据与隐私」页只显示应用内说明，不出现"在浏览器打开"的入口。
    static let privacyPolicyURL: URL? = URL(string: "https://hualycn.github.io/CloudTrek/privacy.html")

    /// 小红书账号 ID：主页地址 `xiaohongshu.com/user/profile/<ID>` 里的那串，不是昵称。
    static let xiaohongshuUserID = "67bb2ef0000000000e01269a"

    /// 唤起小红书 App 的主页深链。
    /// 小红书未公开该 scheme，可能随版本变化；唤起失败时 ExternalAppLauncher 会自动回退网页版，
    /// 因此这里不需要在 Info.plist 声明 LSApplicationQueriesSchemes。
    static var xiaohongshuAppURL: URL? {
        URL(string: "xhsdiscover://user/\(xiaohongshuUserID)")
    }

    /// 小红书主页网页版：未安装 App 时使用；也是审核和用户能直接核对到的公开地址。
    static var xiaohongshuWebURL: URL? {
        URL(string: "https://www.xiaohongshu.com/user/profile/\(xiaohongshuUserID)")
    }
}

// MARK: - 内容页（全屏）

/// 菜单项点击后呈现的内容页：NavigationStack 包装，提供“完成”关闭。
struct SideMenuSheetView: View {
    let sheet: SideMenuSheet
    /// 「我的旅程」用的线路与进度（其余内容页用不到，保持默认空值即可）
    var routes: [Route] = []
    var routeSummaries: [RouteSummary] = []
    /// 首次安装日期：用于「我的旅程」的"已使用 n 天"
    var installDate: Date?

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if sheet == .journey {
                    // 我的旅程：自带滚动与排版，不套用内容页的统一留白。
                    JourneySummaryView(
                        routes: routes,
                        summaries: routeSummaries,
                        installDate: installDate
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            switch sheet {
                            case .help:
                                HelpContent()
                            case .feedback:
                                FeedbackContent()
                            case .features:
                                FeatureGuideContent()
                            case .widgets:
                                WidgetGuideContent()
                            case .privacy:
                                PrivacyContent()
                            case .about:
                                AboutContent()
                            case .journey:
                                EmptyView() // 已在上面单独处理
                            }
                        }
                        .padding(20)
                        .frame(maxWidth: 620)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(sheet.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .pagePinnedAction) {
                    Button(action: { dismiss() }) {
                        Label("完成", systemImage: "checkmark")
                    }
                    .accessibilityLabel("完成")
                    .tint(Color.themeAccentText)
                }
            }
        }
    }
}

/// 内容页通用条目：图标 + 标题 + 说明。
/// 说明页（WidgetGuideContent）与设置页共用，所以必须是 internal。
struct InfoRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.Colors.accentText)
                .frame(width: 34, height: 34)
                .background(Theme.Colors.accent.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.themeSectionTitle)
                    .foregroundStyle(Theme.Colors.ink)
                Text(detail)
                    .font(.themeBody)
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
struct InfoEntry: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let detail: String
}

// MARK: - 使用帮助（常见问题）

/// 常见问题分组：同一主题的问答放一组，方便按"我在纠结什么"来查。
private struct HelpGroup: Identifiable {
    let id = UUID()
    let title: String
    let entries: [InfoEntry]
}

private struct HelpContent: View {
    private let groups: [HelpGroup] = [
        HelpGroup(title: "步数与距离", entries: [
            InfoEntry(icon: "heart.text.square", title: "步数和距离从哪里来？",
                      detail: "读取「健康」App 的「步数」与「步行+跑步距离」两类数据，口径与系统健康 App 一致。App 不读取定位，也不读取其他健康信息。"),
            InfoEntry(icon: "clock.arrow.circlepath", title: "为什么数据比健康 App 慢一点？",
                      detail: "系统会在健康数据更新时通知步里，后台投递可能延迟。打开步里或下拉刷新可以主动同步。"),
            InfoEntry(icon: "sparkles", title: "首次安装为什么从 0 开始？",
                      detail: "线路从选定时开始累计。首页的今日数据与近 7 天记录来自「健康」，可能包括选线之前的运动。"),
            InfoEntry(icon: "internaldrive", title: "数据会上传吗？",
                      detail: "不会。步里没有账号或后台服务。删除 App 会清除应用数据，手动保存到系统相册的明信片仍会保留。"),
        ]),
        HelpGroup(title: "线路与进度", entries: [
            InfoEntry(icon: "arrow.triangle.swap", title: "换一条线路，原来的进度会带过去吗？",
                      detail: "不会。每条线路的进度独立保存，而且只累计「这条线路被选中期间」走过的步数与距离。"),
            InfoEntry(icon: "hourglass", title: "选中线路之前走的步数算吗？",
                      detail: "没有选线时的运动不计入线路。延迟到达的数据按运动开始时间计入当时选中的线路。"),
            InfoEntry(icon: "calendar", title: "很久没打开 App 会怎样？",
                      detail: "下次打开时会把这段时间的数据补记到当时选中的那条线路上；如果当时没有选中线路，这段时间不计入任何线路。"),
            InfoEntry(icon: "arrow.counterclockwise", title: "重置进度会影响伙伴吗？",
                      detail: "重置只清零当前线路上你的累计步数和距离。伙伴位置、旅行日记、手账和其他线路会保留。"),
            InfoEntry(icon: "mappin.and.ellipse", title: "线路里的「节点」是什么？",
                      detail: "是线路上可以点亮的里程碑（城市、景点、垭口等）。走到该节点的里程就会点亮它，并弹出庆祝动画。"),
        ]),
        HelpGroup(title: "旅行手账", entries: [
            InfoEntry(icon: "sunrise", title: "今天想少走一点，怎么改目标？",
                      detail: "在首页展开「晨间旅行计划」，选择轻松、日常或挑战。计划仅在当天生效，次日恢复设置中的常规目标。"),
            InfoEntry(icon: "trophy", title: "周挑战和成就章怎么获得？",
                      detail: "周一开始，完成三项挑战中的两项即可获得周章，全部完成加金星。累计旅行里程达到新档位也会盖章。重置线路会保留这些成就。"),
            InfoEntry(icon: "map", title: "足迹地图和旅行报告在哪里？",
                      detail: "在手账顶部点「足迹地图」查看虚拟线路和已到地点。点「旅行报告」切换月报和年报，点「沿途故事」选择或回看故事结局。"),
            InfoEntry(icon: "square.and.arrow.down", title: "怎么把明信片保存到相册？",
                      detail: "打开明信片，点「保存到相册」。请允许步里添加照片。保存的卡面包含虚拟地点和日期，不含步数、里程和达标信息。"),
            InfoEntry(icon: "photo", title: "如何查看沿途风景？",
                      detail: "选好线路后，点首页的风景图或手账里的「沿途风景」，就能切换晨光、白昼、日落和星夜。插画在手机上绘制，离线也能看。"),
            InfoEntry(icon: "envelope", title: "今天为什么没收到明信片？",
                      detail: "当天有新距离记入线路才会收到明信片。只有步数时不会发卡。同一天换线也只收一张，点开卡片能看到各线路的里程。"),
            InfoEntry(icon: "seal", title: "在哪里查看印章？",
                      detail: "在「手账」里点「旅行护照」。走到沿途地点可以盖章，走完全线或章节还能得到完赛章。打开印章或明信片，点爱心即可收藏。"),
        ]),
        HelpGroup(title: "同行伙伴", entries: [
            InfoEntry(icon: "heart", title: "怎样提升亲密度？",
                      detail: "每天首次摸头或打招呼加 1 点。一起前进加 5 点，当天步数达标再加 3 点。完成周挑战可加 10 点。两位伙伴共享等级，各自保留穿搭与来信。"),
            InfoEntry(icon: "pawprint", title: "伙伴的每日强度能改吗？",
                      detail: "可以。伙伴页点「更换」，可选 3k / 6k / 10k / 15k 四档预设，也可以自定义 500–60000 步/天。"),
            InfoEntry(icon: "figure.walk.arrival", title: "影子模式是什么？",
                      detail: "伙伴用你昨天的步数作为今天的目标，每天 6 点到 22 点前进。读不到昨天的步数时会先休息。"),
            InfoEntry(icon: "arrow.up.arrow.down", title: "伙伴跑到我前面了怎么办？",
                      detail: "伙伴按每天固定强度推进，你走得少它就会领先。可以调低强度，或在伙伴页的「调整伙伴位置」里让它回到起点、与你平齐。"),
            InfoEntry(icon: "questionmark.circle", title: "怎么换伙伴、换线路？",
                      detail: "在伙伴页更换形象，同一线路上的位置会保留。在线路页顶部卡片点「切换线路」，完赛后点「开启新旅程」。伙伴会在原线路暂停，切回来从原位置继续。"),
        ]),
        HelpGroup(title: "其他", entries: [
            InfoEntry(icon: "iphone.and.arrow.forward", title: "换手机能带走进度吗？",
                      detail: "进度只保存在本机，步里不提供跨设备同步。"),
            InfoEntry(icon: "envelope", title: "怎么反馈问题或建议？",
                      detail: "菜单 →「反馈与联系」，可以发邮件，也可以到小红书主页留言。"),
        ]),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("走路的数据怎么变成线路进度、伙伴怎么推进、数据存在哪里——常见问题都在这。")
                .font(.themeBody)
                .foregroundStyle(Theme.Colors.inkSoft)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 10) {
                    Text(group.title)
                        .font(.themeSectionTitle)
                        .foregroundStyle(Theme.Colors.ink)
                    ForEach(group.entries) { entry in
                        InfoRow(icon: entry.icon, title: entry.title, detail: entry.detail)
                    }
                }
            }
        }
    }
}

// MARK: - 反馈与联系

private struct FeedbackContent: View {
    @State private var didCopyEmail = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("遇到问题、想加功能，或者只是想聊聊，都欢迎通过邮箱联系我们。")
                .font(.themeBody)
                .foregroundStyle(Color.themeSecondaryText)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                UIPasteboard.general.string = AppInfo.supportEmail
                didCopyEmail = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: didCopyEmail ? "checkmark.circle.fill" : "doc.on.doc")
                    Text(didCopyEmail ? "邮箱已复制" : "复制邮箱地址")
                }
                .font(.themeBody.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.themeAccentFill)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
            }
            .buttonStyle(.plain)

            Text("联系邮箱：\(AppInfo.supportEmail)")
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
                .fixedSize(horizontal: false, vertical: true)

            // 关注入口：优先唤起小红书 App，未安装时回退网页版。
            Button {
                ExternalAppLauncher.open(
                    appURL: AppInfo.xiaohongshuAppURL,
                    fallbackURL: AppInfo.xiaohongshuWebURL
                )
            } label: {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "heart.text.square")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.themeAccentText)
                        .frame(width: 34, height: 34)
                        .background(Color.themeAccent.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("在小红书关注我们")
                            .font(.themeSectionTitle)
                            .foregroundStyle(Color.themePrimaryText)
                        Text("新线路预告与使用心得都发在这里")
                            .font(.themeBody)
                            .foregroundStyle(Color.themeSecondaryText)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.themeTertiaryText)
                }
                .padding(14)
                .background(Color.themeCard)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
            }
            .buttonStyle(.plain)

            InfoRow(
                icon: "lightbulb",
                title: "这样描述更快解决",
                detail: "写清「哪个页面 + 做了什么操作 + 期望结果」，方便的话附一张截图。"
            )
            InfoRow(
                icon: "info.circle",
                title: "方便我们定位问题",
                detail: "如果方便，请在邮件里写一下 App 版本（\(AppInfo.version)）与系统版本。"
            )
        }
    }
}

// MARK: - 功能说明

private struct FeatureGuideContent: View {
    private let features: [InfoEntry] = [
        InfoEntry(icon: "figure.walk", title: "步数记录", detail: "展示今日和近 7 天的步数、步行与跑步距离。线路只统计选中期间的运动。"),
        InfoEntry(icon: "map", title: "云旅行线路", detail: "把走过的里程映射到内置线路（如大运河、长城等），实时显示你在线路上的位置。"),
        InfoEntry(icon: "mappin.and.ellipse", title: "线路节点", detail: "每条线路按节点分段，已到达、进行中、未到达三种状态一目了然。"),
        InfoEntry(icon: "arrow.triangle.swap", title: "多条线路", detail: "随时切换线路，每条线路独立保存进度，互不影响。"),
        InfoEntry(icon: "pawprint", title: "同行伙伴", detail: "选一位虚拟伙伴一起走同一条线路：它按固定节奏或你昨天的步数前进，超越与被超越都会记进旅行日记。"),
        InfoEntry(icon: "book", title: "旅行日记", detail: "伙伴会在到达新节点、超越或被超越时写下旅途记录，可随时翻看或删除。"),
        InfoEntry(icon: "book.closed", title: "旅行手账", detail: "参与周挑战和沿途故事，查看足迹、月报与年报，在旅行护照里收集地点章、完赛章和成就章。"),
        InfoEntry(icon: "arrow.clockwise", title: "自动同步", detail: "打开 App、回到前台、下拉刷新或收到系统健康数据更新时同步。"),
        InfoEntry(icon: "party.popper", title: "节点庆祝", detail: "抵达节点或路段推进时，弹出庆祝动画为你加油。"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("「步里」把每天的走路变成一场「云旅行」：走得越多，线路上的位置就越靠前。")
                .font(.themeBody)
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

/// 数据与隐私内容页。设置页与侧边菜单共用同一份文案，
/// 因此必须是 internal（c6b2c12 引入；曾被子提交改回 private 导致设置页编译不过）。
struct PrivacyContent: View {
    private let rows: [InfoEntry] = [
        InfoEntry(icon: "eye", title: "读取范围", detail: "仅读取「步数」与「步行+跑步距离」两类数据，不触碰其他健康信息。"),
        InfoEntry(icon: "internaldrive", title: "本地存储", detail: "线路进度与应用设置仅保存在本机，无账号、无后端。"),
        InfoEntry(icon: "hand.raised", title: "绝不上传", detail: "数据保存在本机。步里不保存原始健康样本，也不上传健康数据。"),
        InfoEntry(icon: "internaldrive", title: "本地记录", detail: "步里保存每日汇总、选线时段、同步位置、线路进度、伙伴和日记，用于计算进度和展示趋势。"),
        InfoEntry(icon: "book.closed", title: "旅行手账", detail: "旅行记录、挑战、互动、装扮、来信和故事选择保存在本机。足迹地图只使用虚拟线路的坐标。"),
        InfoEntry(icon: "photo", title: "添加照片", detail: "点「保存到相册」时才请求添加权限。步里不会读取已有照片。相册中的副本由系统管理，可能按你的照片设置同步。"),
        InfoEntry(icon: "square.grid.2x2", title: "桌面和锁屏", detail: "步里与自己的组件共享汇总快照和显示设置。你可以在「组件说明」里隐藏锁屏上的具体步数。"),
        InfoEntry(icon: "gearshape", title: "权限管理", detail: "可随时在 系统设置 → 隐私与安全性 → 健康 → 步里 中开启或关闭授权。"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("步里以隐私为底线：单机运行、无账号体系，你的运动数据只属于你自己。")
                .font(.themeBody)
                .foregroundStyle(Theme.Colors.inkSoft)
                .lineSpacing(3)
                .padding(.bottom, 6)

            ForEach(rows) { row in
                InfoRow(icon: row.icon, title: row.title, detail: row.detail)
            }

            // 已托管在线隐私政策时才出现该入口（App Store 需要公开链接，地址配在 AppInfo 里）。
            if let url = AppInfo.privacyPolicyURL {
                Link(destination: url) {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: "safari")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Theme.Colors.accentText)
                            .frame(width: 34, height: 34)
                            .background(Theme.Colors.accent.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("在线隐私政策")
                                .font(.themeSectionTitle)
                                .foregroundStyle(Theme.Colors.ink)
                            Text("在浏览器中查看完整条款")
                                .font(.themeBody)
                                .foregroundStyle(Theme.Colors.inkSoft)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.Colors.inkFaint)
                    }
                    .padding(14)
                    .background(Theme.Colors.panel)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
                }
                .buttonStyle(.plain)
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
                    Text("步里")
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(Theme.Colors.accent)
                }
                Text("版本 \(AppInfo.version)")
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.inkSoft)
            }
            .frame(maxWidth: .infinity)

            Text("「步里」是一款把日常行走映射为现实线路「云旅行」的运动可视化应用——走一步，就近一点，让每天的走路都有前进的方向。")
                .font(.themeBody)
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

            Text("© 2026 步里")
                .font(.caption2)
                .foregroundStyle(Theme.Colors.inkSoft.opacity(0.7))
                .frame(maxWidth: .infinity)
        }
    }
}
