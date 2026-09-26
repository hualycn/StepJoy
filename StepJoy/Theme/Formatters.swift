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