//
//  Formatters.swift
//  StepJoy / StepJoyWidget 共用（StepJoyWidgetShared 目录同时属于两个 target）
//
//  职责：统一距离、百分比等格式化。
//  依赖：Foundation。
//  被谁使用：App 内各 View、组件视图与组件时间线（禁止在 View 内重复实现）。
//  为什么放在共享目录：组件是独立进程，格式化口径必须与 App 完全一致，
//  放在共享目录可以让两个 target 编译同一份实现，而不是各写一遍。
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

    /// 整数百分比：用于「达成率」这类不需要小数的场景（例如今日目标 124%）。
    static func percent(_ value: Double) -> Int {
        Int(value.rounded())
    }

    /// 百分比文案（不带 % 号，由调用方拼接）：默认保留一位小数。
    ///
    /// 线路进度必须用这个：长线路上走几公里也还是 0.1% 量级，
    /// 取整会让用户长时间看到"0%"而以为进度没动。达成率这类用 `percent(_:)` 即可。
    /// 例：0 → "0.0"、12.34 → "12.3"、100 → "100.0"。
    static func percentText(_ value: Double, decimals: Int = 1) -> String {
        String(format: "%.\(decimals)f", value)
    }

    /// 年月日 时分秒（如 "2026-09-27 20:35:12"）。旅行日记等需要精确到秒的时间展示使用。
    private static let dateTimeFullFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    /// 把日期格式化为「年月日 时分秒」，与日期展示区分开：日期只到天，这里是精确到秒的完整时间。
    static func dateTimeFull(_ date: Date) -> String {
        dateTimeFullFormatter.string(from: date)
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
