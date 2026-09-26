//
//  CompanionRouteProgress.swift
//  StepJoy
//
//  职责：伙伴在单条线路上的独立累计进度（步数 + 距离）。
//  依赖：SwiftData、Companion、Route。
//  被谁使用：CompanionProgressCalculator、线路切换逻辑、位置设置。
//

import Foundation
import SwiftData

@Model
final class CompanionRouteProgress {
    var id: UUID
    var totalSteps: Int
    var totalDistance: Double
    var updatedAt: Date
    /// 伙伴最近一次已到达的节点索引（按线路 order 排序后的位置）。
    /// nil 表示尚未建立基准：首次检查时以当前位置为基准，避免补发历史提醒。
    var lastReachedNodeIndex: Int?
    /// 伙伴在这条线路上的起步时刻：这条线路的「今日渐进量」从此刻起算
    /// （取当天 6:00 与它的较晚者）。切换/首次踏上一条全新线路时写入当下，
    /// 保证伙伴在新线路上从 0 开始，而不是凭空带上当天已经过去的那段时间；
    /// 手动调整位置时也会重置为当下。
    /// 可选类型：nil 表示本字段引入前的旧记录，按当天 6:00 起算（与旧行为一致），
    /// 同时兼容旧版存储的轻量迁移（新增属性不强制非空）。
    var startedAt: Date?

    var companion: Companion
    var route: Route

    init(
        id: UUID = UUID(),
        totalSteps: Int = 0,
        totalDistance: Double = 0,
        updatedAt: Date = .now,
        lastReachedNodeIndex: Int? = nil,
        startedAt: Date? = .now,
        companion: Companion,
        route: Route
    ) {
        self.id = id
        self.totalSteps = totalSteps
        self.totalDistance = totalDistance
        self.updatedAt = updatedAt
        self.lastReachedNodeIndex = lastReachedNodeIndex
        self.startedAt = startedAt
        self.companion = companion
        self.route = route
    }
}
