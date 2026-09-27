//
//  Formatters.swift
//  StepJoy
//
//  职责：统一距离、百分比等格式化。
//  依赖：Foundation。
//  被谁使用：各 View 与组件（禁止在 View 内重复实现）。
//

import Foundation

enum Formatters {
    static func kilometers(_ meters: Double) -> String {
        String(format: "%.1f", meters / 1000)
    }

    static func kilometersRounded(_ meters: Double) -> String {
        let km = meters / 1000
        if km == km.rounded() {
            return String(format: "%.0f", km)
        }
        return String(format: "%.1f", km)
    }

    /// 距离格式化：不足 1 km 显示整米（如 "320 m"），否则显示一位小数公里（如 "1.2 km"）。
    static func distance(_ meters: Double) -> String {
        if meters < 1000 {
            return "\(Int(meters.rounded())) m"
        }
        return String(format: "%.1f km", meters / 1000)
    }

    static func percent(_ value: Double) -> Int {
        Int(value.rounded())
    }

    /// 千分位格式化器。
    ///
    /// `NumberFormatter` 不是线程安全的。工程开启了 `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`，
    /// 因此这个静态成员由主线程隔离，只能在主线程访问——当前所有调用点都在主线程，编译期也无告警。
    /// 若将来需要在后台线程格式化步数，请改为每次调用新建实例（或另建线程安全的实现）。
    private static let stepFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "zh_CN")
        return formatter
    }()

    /// 步数加千分位，例如 12345 -> "12,345"。
    static func steps(_ value: Int) -> String {
        stepFormatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}
