//
//  StepJoyWidgetBundle.swift
//  StepJoyWidget（组件扩展 target）
//
//  职责：组件扩展入口，注册六个组件。
//  依赖：WidgetKit、六个组件定义。
//  被谁使用：系统（@main）。
//

import SwiftUI
import WidgetKit

@main
struct StepJoyWidgetBundle: WidgetBundle {
    var body: some Widget {
        // 顺序即组件画廊里的默认顺序：先最有用的两个，再看陪伴与拓展。
        TodayStepsWidget()
        JourneyWidget()
        CompanionWidget()
        NextStopWidget()
        WeeklyWidget()
        RoutePickerWidget()
    }
}
