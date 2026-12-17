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
    /// 该日数据是否已「定稿」。
    /// - true：日期距今已超过定稿阈值，且已成功从 HealthKit 取过数，之后不再重复查询；
    /// - false / nil（本字段引入前的旧记录）：每次同步都会重新查 HealthKit 并覆盖缓存，
    ///   让 Apple Watch 延迟同步等晚到的数据有机会补上。
    /// 可选类型以兼容旧版存储的轻量迁移（新增属性不强制非空）。
    var isFinalized: Bool

    init(date: Date, steps: Int = 0, distance: Double = 0, isFinalized: Bool = false) {
        self.date = date
        self.steps = steps
        self.distance = distance
        self.isFinalized = isFinalized
    }
}
