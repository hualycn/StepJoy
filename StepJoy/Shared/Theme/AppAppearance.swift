//
//  AppAppearance.swift
//  StepJoy
//
//  职责：外观主题偏好（浅色 / 深色 / 跟随系统）的取值与持久化键。
//       持久化用 UserDefaults（@AppStorage），整个 App 只有一个来源，
//       由 StepJoyApp 统一施加到窗口，设置页只负责写入。
//  依赖：SwiftUI（ColorScheme）、Foundation。
//  被谁使用：StepJoyApp、SettingsView、AppAppearanceTests。
//

import SwiftUI

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    /// UserDefaults 键（@AppStorage 用）。
    /// 这是持久化字段：改名会让已有用户的选择失效，不要随意改动（有测试锁定）。
    static let storageKey = "appAppearance"

    /// 默认值：跟随系统（与加入该设置之前的行为一致）。
    static let defaultValue = AppAppearance.system.rawValue

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    /// 传给 `preferredColorScheme`；nil 表示跟随系统。
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension View {
    /// 让本视图（尤其是 sheet / fullScreenCover 这类由系统单独承载的呈现）跟随 App 的外观设置。
    ///
    /// 为什么需要单独贴一次：`preferredColorScheme` 是 preference，只会向上冒泡到承载它的呈现。
    /// 设置页改外观时，窗口样式会立刻更新（身后的主页随之变色），但**已经打开**的 sheet 由系统
    /// 单独承载，不会重新取用根视图的 preference——表现就是"主页变了、设置页没变，关掉重开才生效"。
    /// 在呈现内容上再贴一次本修饰符，它就能立即跟随。
    func appAppearance() -> some View {
        modifier(AppAppearanceModifier())
    }
}

private struct AppAppearanceModifier: ViewModifier {
    /// 与 StepJoyApp / SettingsView 共用同一个 UserDefaults 键，改完立即生效。
    @AppStorage(AppAppearance.storageKey) private var appearanceRawValue = AppAppearance.defaultValue

    func body(content: Content) -> some View {
        // 取值非法（历史脏数据）时按"跟随系统"处理。
        content.preferredColorScheme(AppAppearance(rawValue: appearanceRawValue)?.colorScheme)
    }
}
