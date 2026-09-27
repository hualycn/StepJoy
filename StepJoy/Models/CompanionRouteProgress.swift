//
//  CompanionRouteProgress.swift
//  StepJoy
//
//  职责：伙伴在单条线路上的独立进度记录（当前位置 + 今日实际运动 + 今日目标段 + 事件基准）。
//  依赖：SwiftData、Companion、Route。
//  被谁使用：CompanionProgressCalculator、CompanionProgressService、线路切换逻辑、位置设置。
//
//  口径（每 (伙伴, 线路) 一条）：
//  - position：当前位置（米），复用 `totalDistance` 这个存储列；
//  - todayMovement：今日实际运动（米），只由结算写入，界面直接读它；
//  - settledAt：结算锚点，同时是这条线路当前目标的生效时刻；
//  - 今日目标段：daySegmentStart / todayMovementPrior / todayTargetSteps / todayTargetResolved，
//    用于"数据到齐后重算取差"：今日量 = prior + 目标 × 0.7 × 今日段活跃窗口比例。
//
//  新增字段一律可选，兼容旧版存储的轻量迁移（新增属性不强制非空）。
//

import Foundation
import SwiftData

@Model
final class CompanionRouteProgress {
    var id: UUID
    var totalSteps: Int
    /// 伙伴在这条线路上的**当前位置**（米）。
    ///
    /// 这个存储列旧口径是"历史累计（不含今日渐进）"，新口径直接把它当作位置使用：
    /// 结算时把当日应走的量按"重算取差"写进来，其余地方只读、不再按时间投影。
    var totalDistance: Double
    var updatedAt: Date
    /// 今日实际运动（米）。只由结算写入；界面上的"伙伴今日步数/距离"直接读它。
    var todayMovement: Double?
    /// 结算锚点：上一次结算到的时刻，也是这条线路"当前目标"的生效时刻。
    /// 跨天时据此把 [settledAt, 今天 0 点) 的历史段按逐日 6:00–22:00 窗口结清加进位置。
    /// nil 表示本字段引入前的旧记录：不做跨天补齐，今日从当天活跃窗口起点（或现在）起算。
    var settledAt: Date?
    /// 今日目标段的起点：今日量只从这一刻起按目标推进
    /// （切走线路冻结，中途切入当天只从切入时刻起算）。
    var daySegmentStart: Date?
    /// 今日目标段之前已计入的今日运动量（米）。目标变化时把已计入的部分沉淀到这里，
    /// 新目标只影响之后的时段（当日按分段，位置不跳）。
    var todayMovementPrior: Double?
    /// 今日目标步数（已解析）：固定模式取 dailySteps，影子模式取用户前一天步数。
    var todayTargetSteps: Int?
    /// 今日目标是否已解析。影子模式还没读到昨天步数记录时为 false：
    /// 目标按 0 计（当天伙伴休息），并允许数据到齐后当天重结算一次。
    var todayTargetResolved: Bool?
    /// 伙伴最近一次已到达的节点索引（按线路 order 排序后的位置）。
    /// nil 表示尚未建立基准：首次检查时以当前位置为基准，避免补发历史提醒。
    /// 手动调整位置时单调不回退（max(旧, 新)），既不补发也不撤销节点日记。
    var lastReachedNodeIndex: Int?
    /// 伙伴在这条线路上「上一次已知的领先者」（OvertakeType 原始值）。
    ///
    /// 超越判定必须和"上一次是谁在前"比较，而超越事件表里可能一条都没有（首次）。
    /// 早先的实现用"最新一条超越事件"反推基准，于是首次判定永远建立不了基准、
    /// 也就永远检测不到超越（伙伴竞技相关的特效/通知/统计全部恒为 0）。基准改为独立持久化。
    /// 可选类型：nil 表示尚未建立基准（首启、手动调整位置后或本字段引入前的旧记录），首次判定时写入。
    var lastOvertakeLeaderRaw: String?

    var companion: Companion
    var route: Route

    init(
        id: UUID = UUID(),
        totalSteps: Int = 0,
        totalDistance: Double = 0,
        updatedAt: Date = .now,
        todayMovement: Double? = 0,
        settledAt: Date? = nil,
        daySegmentStart: Date? = nil,
        todayMovementPrior: Double? = 0,
        todayTargetSteps: Int? = nil,
        todayTargetResolved: Bool? = false,
        lastReachedNodeIndex: Int? = nil,
        lastOvertakeLeader: OvertakeType? = nil,
        companion: Companion,
        route: Route
    ) {
        self.id = id
        self.totalSteps = totalSteps
        self.totalDistance = totalDistance
        self.updatedAt = updatedAt
        self.todayMovement = todayMovement
        self.settledAt = settledAt
        self.daySegmentStart = daySegmentStart
        self.todayMovementPrior = todayMovementPrior
        self.todayTargetSteps = todayTargetSteps
        self.todayTargetResolved = todayTargetResolved
        self.lastReachedNodeIndex = lastReachedNodeIndex
        self.lastOvertakeLeaderRaw = lastOvertakeLeader?.rawValue
        self.companion = companion
        self.route = route
    }

    /// 类型安全的访问：读写都落到持久化的 `lastOvertakeLeaderRaw`。
    var lastOvertakeLeader: OvertakeType? {
        get { lastOvertakeLeaderRaw.flatMap(OvertakeType.init(rawValue:)) }
        set { lastOvertakeLeaderRaw = newValue?.rawValue }
    }
}
