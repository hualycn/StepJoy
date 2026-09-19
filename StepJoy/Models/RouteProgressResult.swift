//
//  RouteProgressResult.swift
//  StepJoy
//
//  职责：线路进度计算结果值类型。
//  依赖：无。
//  被谁使用：ProgressCalculating 及其实现、CelebrationRule、MainViewModel。
//

import Foundation

struct RouteProgressResult: Equatable {
    let overallPercent: Double
    let prevIndex: Int?
    let nextIndex: Int?
    let segmentPercent: Double
    let remaining: Double

    static let zero = RouteProgressResult(
        overallPercent: 0,
        prevIndex: nil,
        nextIndex: nil,
        segmentPercent: 0,
        remaining: 0
    )
}