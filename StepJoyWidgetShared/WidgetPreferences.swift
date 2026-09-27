//
//  WidgetPreferences.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：组件的用户偏好（锁屏是否显示具体步数、近 7 天看步数还是距离）。
//  依赖：Foundation。
//  被谁使用：WidgetGuideContent（说明页开关）、ToggleWeeklyMetricIntent（交互式组件）、组件视图。
//
//  为什么放 App Group：组件是独立进程，`@State`/`AppStorage` 都活不过一次时间线刷新；
//  交互式组件改的偏好必须落到共享容器，App 与组件才能读到同一份值。
//

import Foundation

/// 近 7 天组件的指标口径。
enum WidgetWeeklyMetric: String, Codable, CaseIterable {
    case steps
    case distance

    var title: String {
        switch self {
        case .steps: return "步数"
        case .distance: return "距离"
        }
    }

    var toggled: WidgetWeeklyMetric {
        self == .steps ? .distance : .steps
    }
}

/// 组件相关的用户偏好。
enum WidgetPreferences {
    static let hideLockScreenStepsKey = "widget.hideLockScreenSteps"
    static let weeklyMetricKey = "widget.weeklyMetric"

    private static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: WidgetSnapshotStore.appGroupID)
    }

    /// 锁屏组件是否隐藏具体步数（默认 false：显示步数）。
    /// 关闭后锁屏只显示目标达成率与状态词，适合把手机放在工位的用户。
    static func hideLockScreenSteps(in defaults: UserDefaults? = WidgetPreferences.sharedDefaults) -> Bool {
        defaults?.bool(forKey: hideLockScreenStepsKey) ?? false
    }

    static func setHideLockScreenSteps(_ value: Bool, in defaults: UserDefaults? = WidgetPreferences.sharedDefaults) {
        defaults?.set(value, forKey: hideLockScreenStepsKey)
    }

    /// 近 7 天组件当前口径（默认步数）。
    static func weeklyMetric(in defaults: UserDefaults? = WidgetPreferences.sharedDefaults) -> WidgetWeeklyMetric {
        guard let raw = defaults?.string(forKey: weeklyMetricKey),
              let metric = WidgetWeeklyMetric(rawValue: raw) else { return .steps }
        return metric
    }

    static func setWeeklyMetric(_ metric: WidgetWeeklyMetric, in defaults: UserDefaults? = WidgetPreferences.sharedDefaults) {
        defaults?.set(metric.rawValue, forKey: weeklyMetricKey)
    }
}

/// 组件渲染上下文：一次时间线条目渲染所需的用户偏好。
struct WidgetRenderContext: Equatable {
    /// 该条目是否处于「晚间」（22:00 之后）：文案从"还差多少"切到"今天走到这里，很好"。
    var isEvening: Bool
    var hideLockScreenSteps: Bool
    var weeklyMetric: WidgetWeeklyMetric

    static let `default` = WidgetRenderContext(isEvening: false, hideLockScreenSteps: false, weeklyMetric: .steps)
}
