//
//  HealthIncrement.swift
//  StepJoy
//
//  职责：HealthKit 增量同步的值类型（新增数据快照 + 下次同步使用的锚点）。
//  依赖：Foundation、HealthSnapshot。
//  被谁使用：HealthDataProvider 及其实现、MainViewModel、AppState（持久化锚点）。
//

import Foundation

/// 增量同步锚点：分别对应步数与距离两类样本（已归档的 HKQueryAnchor）。
///
/// 有锚点时 HealthKit 只返回「自上次同步以来新增」的样本，
/// 天然保证同一笔数据不会被前后两次同步重复计入；nil 表示尚未建立锚点（首次同步）。
struct HealthSyncAnchor: Equatable {
    var steps: Data?
    var distance: Data?

    static let empty = HealthSyncAnchor(steps: nil, distance: nil)
}

/// 一次增量同步的结果：新增的步数与距离，以及供下次同步使用的锚点。
struct HealthIncrement: Equatable {
    let snapshot: HealthSnapshot
    let anchor: HealthSyncAnchor
}
