//
//  HealthSnapshot.swift
//  StepJoy
//
//  职责：健康数据快照值类型（步数 + 距离）。
//       刻意只有这两项：本 App 只申请这两类读取权限，
//       界面上的卡路里/活动分钟是按步数估算的，不属于健康数据。
//  依赖：无。
//  被谁使用：HealthDataProvider 及其实现、MainViewModel。
//

import Foundation

struct HealthSnapshot: Equatable {
    let steps: Int
    let distance: Double
    let hasData: Bool

    init(steps: Int, distance: Double, hasData: Bool = true) {
        self.steps = steps
        self.distance = distance
        self.hasData = hasData
    }
}
