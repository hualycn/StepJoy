//
//  DailyStepRecord.swift
//  StepJoy
//
//  职责：每日步数与距离缓存（当天之前的数据持久化，当天实时查询不缓存）。
//       用于首页「近 7 天」趋势图表，跨天后自动滚动更新。
//  依赖：SwiftData。
//  被谁使用：MainViewModel、HomeTab。
//

import Foundation
import SwiftData

@Model
final class DailyStepRecord {
    /// 日期（当天 00:00:00）
    @Attribute(.unique) var date: Date
    var steps: Int
    var distance: Double
    /// 无数据的占位只用于图表，不落库。
    var hasData: Bool
    var isFinalized: Bool

    init(date: Date, steps: Int = 0, distance: Double = 0, isFinalized: Bool = false, hasData: Bool = true) {
        self.date = date
        self.steps = steps
        self.hasData = hasData
        self.distance = distance
        self.isFinalized = isFinalized
    }
}
