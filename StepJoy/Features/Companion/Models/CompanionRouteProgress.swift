// 每条线路共用一份伙伴位置，切换形象时转移归属。
// 保存结算时刻、当日运动量、当前强度的生效时刻和事件基准。
// 依赖 SwiftData，由 CompanionProgressService 写入。

import Foundation
import SwiftData

@Model
final class CompanionRouteProgress {
    @Attribute(.unique) var routeID: UUID
    var id: UUID
    var totalSteps: Int
    var totalDistance: Double
    var updatedAt: Date
    var todayMovement: Double
    var settledAt: Date
    var daySegmentStart: Date
    var todayMovementPrior: Double
    var todayTargetSteps: Int?
    var todayTargetResolved: Bool
    var lastReachedNodeIndex: Int?
    var lastOvertakeLeaderRaw: String?

    var companion: Companion
    var route: Route

    init(
        id: UUID = UUID(),
        totalSteps: Int = 0,
        totalDistance: Double = 0,
        updatedAt: Date = .now,
        todayMovement: Double = 0,
        settledAt: Date? = nil,
        daySegmentStart: Date? = nil,
        todayMovementPrior: Double = 0,
        todayTargetSteps: Int? = nil,
        todayTargetResolved: Bool = false,
        lastReachedNodeIndex: Int? = nil,
        lastOvertakeLeader: OvertakeType? = nil,
        companion: Companion,
        route: Route
    ) {
        self.routeID = route.id
        self.id = id
        self.totalSteps = totalSteps
        self.totalDistance = totalDistance
        self.updatedAt = updatedAt
        self.todayMovement = todayMovement
        self.settledAt = settledAt ?? updatedAt
        self.daySegmentStart = daySegmentStart ?? updatedAt
        self.todayMovementPrior = todayMovementPrior
        self.todayTargetSteps = todayTargetSteps
        self.todayTargetResolved = todayTargetResolved
        self.lastReachedNodeIndex = lastReachedNodeIndex
        self.lastOvertakeLeaderRaw = lastOvertakeLeader?.rawValue
        self.companion = companion
        self.route = route
    }

    var lastOvertakeLeader: OvertakeType? {
        get { lastOvertakeLeaderRaw.flatMap(OvertakeType.init(rawValue:)) }
        set { lastOvertakeLeaderRaw = newValue?.rawValue }
    }
}
