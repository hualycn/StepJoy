//
//  Theme.swift
//  StepJoy
//
//  职责：集中定义颜色、圆角等 UI 常量。
//       视觉原则：单一主色（绿）+ 中性灰阶，扁平化，无描边、无阴影、无多余分隔线。
//  依赖：SwiftUI。
//  被谁使用：所有 View 与组件。
//

import SwiftUI

enum Theme {
    enum Colors {
        /// 主色：暖橙，用于进度环、强调文字、已到达节点。
        static let accent = Color(hex: 0xff8a5b)
        static let background = Color(hex: 0xf8f7f4)
        static let panel = Color.white
        static let ink = Color(hex: 0x3a4a5a)
        static let inkSoft = Color(hex: 0x8b98a5)
        static let track = Color(hex: 0xece9e3)
    }

    enum Radius {
        static let card: CGFloat = 20
        static let option: CGFloat = 16
    }
}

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
}
