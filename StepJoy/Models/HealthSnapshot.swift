//
//  HealthSnapshot.swift
//  StepJoy
//
//  职责：健康数据快照值类型（步数 + 距离）。
//  依赖：无。
//  被谁使用：HealthDataProvider 及其实现、MainViewModel。
//

import Foundation

struct HealthSnapshot: Equatable {
    let steps: Int
    let distance: Double
}