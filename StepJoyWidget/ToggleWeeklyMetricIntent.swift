//
//  ToggleWeeklyMetricIntent.swift
//  StepJoyWidget（组件扩展 target）
//
//  职责：「近 7 天」组件的交互式按钮——在步数与距离之间切换口径。
//  依赖：AppIntents、WidgetKit、WidgetPreferences。
//  被谁使用：WeeklyWidgetView。
//
//  为什么能直接改：口径偏好写在 App Group 里，改完立刻让该组件重新取时间线，
//  不是组件内的临时状态（组件里的 @State 活不过一次刷新）。
//

import AppIntents
import WidgetKit

struct ToggleWeeklyMetricIntent: AppIntent {
    static var title: LocalizedStringResource = "切换近 7 天口径"
    static var description = IntentDescription("在步数与距离之间切换近 7 天的展示口径。")

    /// 只是换个口径，不需要把用户拉到 App 里。
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        let current = WidgetPreferences.weeklyMetric()
        WidgetPreferences.setWeeklyMetric(current.toggled)
        WidgetCenter.shared.reloadTimelines(ofKind: StepJoyWidgetKind.weekly)
        return .result()
    }
}
