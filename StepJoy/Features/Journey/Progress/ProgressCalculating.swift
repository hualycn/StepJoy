//
//  ProgressCalculating.swift
//  StepJoy
//
//  职责：抽象线路进度计算（纯函数）。
//  依赖：RouteProgressResult。
//  被谁使用：MainViewModel；实现 ProgressCalculator（单元测试直接覆盖，无需 Mock）。
//

import Foundation

protocol ProgressCalculating {
    func calculate(distance: Double, nodeDistances: [Double]) -> RouteProgressResult
}