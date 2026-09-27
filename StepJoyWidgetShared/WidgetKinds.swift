//
//  WidgetKinds.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：组件 kind 标识与深链地址常量。
//  依赖：Foundation。
//  被谁使用：组件定义（StaticConfiguration 的 kind）、ToggleWeeklyMetricIntent、
//           WidgetSnapshotBuilderTests、App 的深链路由与 DEBUG 预览页。
//
//  kind 是组件刷新的定位标识（`WidgetCenter.reloadTimelines(ofKind:)`），
//  一旦上架就不能改：改名等于换了一个新组件，用户桌面上已添加的实例会失效。
//

import Foundation

/// 组件 kind 标识（与组件定义里的 `kind:` 必须逐字一致）。
enum StepJoyWidgetKind {
    static let todaySteps = "TodayStepsWidget"
    static let journey = "JourneyWidget"
    static let companion = "CompanionWidget"
    static let nextStop = "NextStopWidget"
    static let weekly = "WeeklyWidget"
    static let routePicker = "RoutePickerWidget"
}

/// 组件与说明页使用的深链。
enum WidgetDeepLink {
    static let today = URL(string: "stepjoy://today")
    static let journey = URL(string: "stepjoy://journey")
    static let routePicker = URL(string: "stepjoy://routes/picker")
    static let companion = URL(string: "stepjoy://companion")
    static let companionDiary = URL(string: "stepjoy://companion/diary")
    static let settingsGoal = URL(string: "stepjoy://settings/goal")
    static let guide = URL(string: "stepjoy://widgets")
}
