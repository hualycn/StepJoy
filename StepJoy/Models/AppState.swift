//
//  AppState.swift
//  StepJoy
//
//  职责：应用全局状态（首次安装日期 + 当前选中线路 + 全局同步游标），唯一一条记录。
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

    init(id: UUID = UUID(), installDate: Date = .now, currentRoute: Route? = nil, lastSyncAt: Date? = nil) {
        self.id = id
        self.installDate = installDate
        self.currentRoute = currentRoute
        self.lastSyncAt = lastSyncAt
    }
}