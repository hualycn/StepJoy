//
//  StepGoalInput.swift
//  StepJoy
//
//  职责：每日步数目标的输入口径（解析 + 上下限收敛），与伙伴强度的 Companion.normalizedIntensity 同一套做法：
//       忽略千分位与空格，越界收敛到允许区间，无法解析时返回 nil（保持原值）。
//       此前设置页直接 `Int(text)` 落库，可以写入 999999999 这类没有意义的目标。
//  依赖：无。
//  被谁使用：SettingsView。
//

import Foundation

enum StepGoalInput {
    /// 允许的目标区间（步/天）。
    static let range: ClosedRange<Int> = 1_000...100_000

    static func normalized(from text: String) -> Int? {
        // 千分位分隔符、空格等一律忽略，只保留数字。
        let digits = text.filter { $0.isASCII && $0.isNumber }
        guard let value = Int(digits), value > 0 else { return nil }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}
