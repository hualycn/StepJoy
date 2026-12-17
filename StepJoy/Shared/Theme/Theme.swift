//
//  Theme.swift
//  StepJoy
//
//  职责：集中定义颜色与圆角常量，自动适配 Light / Dark 模式。
//  视觉原则：单一主色（橙）+ 中性灰阶，扁平化。
//  依赖：SwiftUI。
//  被谁使用：所有 View 与组件。
//

import SwiftUI

enum Theme {
    // MARK: - 颜色

    enum Colors {
        /// 主色：暖橙，用于进度环、强调文字、已到达节点。
        static let accent = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 1.0, green: 0.65, blue: 0.45, alpha: 1)
                : UIColor(hex: 0xff8a5b)
        })
        /// 强调文字色：主色的加深版本，专用于文字与实心按钮底色。
        /// 原因：亮橙 #FF8A5B 上的白字对比度仅约 2.3:1、橙字压浅底约 2.2:1，均低于 WCAG AA 的 4.5:1；
        /// 加深到 #C8501F 后白字对比度约 4.5:1，满足户外可读性要求。
        /// 亮橙 accent 仅用于填充块、图标、进度环等装饰性场景。
        static let accentText = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 1.0, green: 0.72, blue: 0.55, alpha: 1)
                : UIColor(hex: 0xc8501f)
        })
        /// 实心按钮的底色：白字压在上面，两种模式下都必须够深（≥4.5:1）。
        /// 不能复用 accentText —— 它在深色模式下是浅橙（#FFB88C），白字压上去只有约 1.7:1，
        /// 表现就是"深色模式里主按钮看不清"。文字色仍然用 accentText。
        static let accentFill = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.74, green: 0.30, blue: 0.12, alpha: 1)
                : UIColor(hex: 0xc8501f)
        })
        /// 伙伴标记浅橙（地图上的伙伴位置标记）
        static let companionMarker = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.98, green: 0.78, blue: 0.55, alpha: 1)
                : UIColor(red: 0.95, green: 0.70, blue: 0.40, alpha: 1)
        })
        /// 页面背景：极淡的暖色。白色卡片因此能在页面上自然"浮"起来，不必再靠第二种卡片底色分层。
        /// 底色比初版再浅一档：大面积铺色时饱和度越高越容易显脏，浅到接近白纸才能让白卡与暖块都站得住。
        ///
        /// 深色模式：浅色模式靠"白卡 + 投影"分层，而深色模式下投影压在同色底上等于没有，
        /// 页底与卡片只要亮度接近，卡片边界就会整个消失（旧值 #211B14 / #241C16 的相对亮度比仅 1.02）。
        /// 因此深色模式改成"页面压深、卡片抬亮"：页底 #191510，卡片 #32281E，相对亮度比约 1.26，
        /// 与系统深色分组列表的分层量级一致（#121212 / #1E1E1E 约 1.25），不靠描边也能看出卡片边界。
        static let background = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.098, green: 0.082, blue: 0.063, alpha: 1)
                : UIColor(hex: 0xfef6ec)
        })
        /// 卡片/面板背景：白色。层级靠间距与投影区分，内容页不再出现两种卡片底色。
        /// 深色模式：比页底亮约一档（见 background 的说明），保证卡片边界清晰。
        static let panel = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.196, green: 0.157, blue: 0.118, alpha: 1)
                : UIColor.white
        })
        /// 暖色强调卡片背景：用于嵌入白色卡片或页面上的"暖块"（如线路页端点框、伙伴页强调卡）。
        /// 底色改为淡橙后，这里必须比页面底色更深一档，否则强调卡会和背景糊在一起。
        /// 深色模式：必须比普通卡片再亮一档，否则强调卡与普通卡糊在一起（跟随卡片一起抬高）。
        static let cardWarm = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.300, green: 0.230, blue: 0.175, alpha: 1)
                : UIColor(hex: 0xffe7d3)
        })
        /// 主要文字
        static let ink = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor.white
                : UIColor(hex: 0x3a4a5a)
        })
        /// 次要文字
        static let inkSoft = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor.lightGray
                : UIColor(hex: 0x616d79)
        })
        /// 三级文字（最小号说明）：比次要文字更淡，形成三级层次。
        /// 深色模式改用中性 58% 灰：卡片抬亮后，原来的 darkGray 压在卡片上只剩约 1.9:1，说明文字会看不清。
        static let inkFaint = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(white: 0.58, alpha: 1)
                : UIColor(hex: 0x7f8b97)
        })
        /// 进度轨道/分割线：跟着暖色底走，避免冷灰在白卡与暖底之间跳色。
        /// 深色模式：比卡片再亮一档，分隔线与进度轨道落在卡片上才看得见。
        static let track = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.310, green: 0.255, blue: 0.210, alpha: 1)
                : UIColor(hex: 0xf1e3d5)
        })
        /// 未选中卡片的淡填充：选择器/设置里的"未选中"状态统一用它。
        /// 之前各处写 `Color.gray.opacity(0.05)`，深色模式下几乎不可见。
        static let subtleFill = track.opacity(0.55)
        /// 领先绿色
        static let leadGreen = Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: 0.40, green: 0.80, blue: 0.50, alpha: 1)
                : UIColor(red: 0.20, green: 0.60, blue: 0.35, alpha: 1)
        })
    }

    // MARK: - 圆角

    enum Radius {
        /// 大卡片圆角
        static let card: CGFloat = 16
        /// 小卡片/按钮圆角
        static let small: CGFloat = 12
        /// 选项/胶囊圆角
        static let option: CGFloat = 14
        /// 全圆角（胶囊）
        static let pill: CGFloat = 20
    }

    // MARK: - 动效时长

    enum Timing {
        /// 顶部/底部提示横幅的自动消失时长。
        /// 统一成一个值：同类"看一眼就够"的反馈不该一个 3 秒、一个 3.5 秒。
        static let banner: Duration = .seconds(3.5)
    }

    // MARK: - 字号

    /// 语义化字号：全部使用系统文本样式，自动跟随「动态字体」缩放。
    /// View 层不再直接写 `.system(size:)`，保证统一与可访问性。
    enum Text {
        /// 页面主标题（对应设计稿 20~22pt）
        static let pageTitle = Font.title3.weight(.bold)
        /// 卡片标题 / 强调标题（对应设计稿 16~17pt）
        static let sectionTitle = Font.headline
        /// 大号数字（对应设计稿 28~30pt）
        static let metricLarge = Font.title.weight(.bold)
        /// 主角数字（今日完成度等，全页最大字号）
        static let metricHero = Font.largeTitle.weight(.bold)
        /// 中号数字（对应设计稿 18~22pt）
        static let metricMedium = Font.title3.weight(.bold)
        /// 正文（对应设计稿 15pt）
        static let body = Font.subheadline
        /// 次要说明（对应设计稿 13~14pt）
        static let footnote = Font.footnote
        /// 最小号标注（对应设计稿 11~12pt）
        static let caption = Font.caption
    }

}

// MARK: - Color 扩展

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xff) / 255,
            green: Double((hex >> 8) & 0xff) / 255,
            blue: Double(hex & 0xff) / 255,
            opacity: alpha
        )
    }

    /// 页面背景
    static let themeBackground = Theme.Colors.background
    /// 卡片背景
    static let themeCard = Theme.Colors.panel
    /// 暖色调卡片背景
    static let themeCardWarm = Theme.Colors.cardWarm
    /// 主要文字
    static let themePrimaryText = Theme.Colors.ink
    /// 次要文字
    static let themeSecondaryText = Theme.Colors.inkSoft
    /// 三级文字
    static let themeTertiaryText = Theme.Colors.inkFaint
    /// 品牌主色（橙色）
    static let themeAccent = Theme.Colors.accent
    /// 强调文字色（加深橙，用于文字与实心按钮）
    static let themeAccentText = Theme.Colors.accentText
    /// 实心按钮底色（白字压在上面，深色模式下也不会糊）
    static let themeAccentFill = Theme.Colors.accentFill
    /// 伙伴标记浅橙
    static let themeCompanionMarker = Theme.Colors.companionMarker
    /// 进度条轨道
    static let themeTrack = Theme.Colors.track
    /// 未选中卡片的淡填充
    static let themeSubtleFill = Theme.Colors.subtleFill
    /// 领先绿色
    static let themeLeadGreen = Theme.Colors.leadGreen
}

// MARK: - 语义字号

/// 统一用系统文本样式表达字号，自动跟随「动态字体」缩放。
extension Font {
    static let themePageTitle = Theme.Text.pageTitle
    static let themeSectionTitle = Theme.Text.sectionTitle
    static let themeMetricLarge = Theme.Text.metricLarge
    static let themeMetricHero = Theme.Text.metricHero
    static let themeMetricMedium = Theme.Text.metricMedium
    static let themeBody = Theme.Text.body
    static let themeFootnote = Theme.Text.footnote
    static let themeCaption = Theme.Text.caption
}


extension UIColor {
    convenience init(hex: UInt, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xff) / 255,
            green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255,
            alpha: alpha
        )
    }
}
