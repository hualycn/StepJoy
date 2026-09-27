//
//  WidgetTheme.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：组件专用配色与字号常量。
//  依赖：SwiftUI。
//  被谁使用：StepJoyWidgetShared/WidgetViews 下的全部组件视图。
//
//  与 App 的关系：色值与 `StepJoy/Theme/Theme.swift` 的 Theme.Colors 同源。
//  之所以单独定义一份：组件是独立进程，且需要按 family 分别处理
//  （锁屏 family 是单色渲染、不能靠颜色传递语义）。改 Theme.Colors 时务必同步这里。
//

import SwiftUI

enum WidgetTheme {
    /// 主色暖橙：用于进度填充、装饰图标。
    static let accent = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 1.0, green: 0.65, blue: 0.45, alpha: 1)
            : UIColor(red: 1.0, green: 0.54, blue: 0.36, alpha: 1)
    })

    /// 强调文字色（加深版主色）：橙字压浅底时的对比度才够。
    static let accentText = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 1.0, green: 0.72, blue: 0.55, alpha: 1)
            : UIColor(red: 0.78, green: 0.31, blue: 0.12, alpha: 1)
    })

    /// 达标绿。
    static let leadGreen = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.40, green: 0.80, blue: 0.50, alpha: 1)
            : UIColor(red: 0.20, green: 0.60, blue: 0.35, alpha: 1)
    })

    /// 伙伴标记色。
    static let companion = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.98, green: 0.78, blue: 0.55, alpha: 1)
            : UIColor(red: 0.95, green: 0.70, blue: 0.40, alpha: 1)
    })

    /// 组件背景（首页 family）：浅色白卡、深色抬亮一档，与 App 卡片分层规则一致。
    static let card = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.196, green: 0.157, blue: 0.118, alpha: 1)
            : UIColor.white
    })

    /// 暖色块（路段框、强调块）。
    static let warm = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.300, green: 0.230, blue: 0.175, alpha: 1)
            : UIColor(red: 1.0, green: 0.906, blue: 0.827, alpha: 1)
    })

    /// 进度轨道 / 分隔线。
    static let track = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.310, green: 0.255, blue: 0.210, alpha: 1)
            : UIColor(red: 0.945, green: 0.890, blue: 0.835, alpha: 1)
    })

    /// 主要文字。
    static let ink = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor.white
            : UIColor(red: 0.227, green: 0.290, blue: 0.353, alpha: 1)
    })

    /// 次要文字。
    static let inkSoft = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor.lightGray
            : UIColor(red: 0.380, green: 0.427, blue: 0.475, alpha: 1)
    })

    /// 三级文字（最小号说明）。
    static let inkFaint = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(white: 0.58, alpha: 1)
            : UIColor(red: 0.498, green: 0.545, blue: 0.592, alpha: 1)
    })

    /// 组件内圆角（首页 family 用大圆角卡片，内嵌小卡用中圆角）。
    enum Radius {
        static let inner: CGFloat = 13
        static let chip: CGFloat = 999
    }
}

/// 组件字号。
///
/// 组件内不使用 Dynamic Type（系统在组件里也不会放大），因此字号固定；
/// 但每个 family 的主数字都必须大到"一眼可读"：小尺寸 ≥ 26pt、中/大尺寸主数字 ≥ 30pt。
enum WidgetFont {
    static let metricHuge: CGFloat = 42
    static let metricLarge: CGFloat = 30
    static let metricMedium: CGFloat = 24
    static let title: CGFloat = 13
    static let body: CGFloat = 12
    static let footnote: CGFloat = 11
    static let caption: CGFloat = 10
}
