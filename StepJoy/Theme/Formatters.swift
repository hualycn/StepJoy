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