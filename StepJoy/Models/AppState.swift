//
//  AppState.swift
//  StepJoy
//
//  职责：应用全局状态（首次安装日期 + 当前选中线路 + 全局同步游标/锚点 + 当前伙伴 + 每日步数目标），唯一一条记录。
//  依赖：SwiftData、Route。
//  被谁使用：SeedDataImporter、ProgressStoring 实现、MainViewModel。
//

import Foundation
import SwiftData

@Model
final class AppState {
    var id: UUID
    var installDate: Date
    var currentRoute: Route?
    /// 全局 HealthKit 增量同步游标：最后一次成功同步到线路进度的时间。
    /// 所有线路共用这一个游标，保证每笔步数/距离只计入一次（计入同步时的选中线路），
    /// 切换线路不会让同一时间窗的数据被多条线路重复累计。
    /// 可选类型：nil 表示尚未同步过任何数据；同时兼容旧版存储的轻量迁移（新增属性不强制非空）。
    var lastSyncAt: Date?
    /// 增量同步锚点：步数样本（已归档的 HKQueryAnchor）。与 lastSyncAt 配合保证每笔数据只计一次。
    /// 可选类型：兼容旧版存储的轻量迁移（新增属性不强制非空）。
    var stepAnchor: Data?
    /// 增量同步锚点：步行+跑步距离样本（已归档的 HKQueryAnchor）。
    var distanceAnchor: Data?
    /// 当前激活的同行伙伴，nil 表示未启用伙伴功能。
    var currentCompanion: Companion?
    /// 用户每日步数目标，默认 6000。
    /// 可选类型：兼容旧版存储的轻量迁移（新增属性不强制非空），nil 视为默认 6000。
    var dailyStepGoal: Int?

    init(
        id: UUID = UUID(),
        installDate: Date = .now,
        currentRoute: Route? = nil,
        lastSyncAt: Date? = nil,
        stepAnchor: Data? = nil,
        distanceAnchor: Data? = nil,
        currentCompanion: Companion? = nil,
        dailyStepGoal: Int? = 6000
    ) {
        self.id = id
        self.installDate = installDate
        self.currentRoute = currentRoute
        self.lastSyncAt = lastSyncAt
        self.stepAnchor = stepAnchor
        self.distanceAnchor = distanceAnchor
        self.currentCompanion = currentCompanion
        self.dailyStepGoal = dailyStepGoal
    }
}
