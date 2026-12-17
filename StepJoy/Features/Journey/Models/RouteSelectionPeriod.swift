// 选择线路时记录左闭右开的时间区间。
// 依赖 SwiftData。只保存区间和累计量，不保存健康样本。
// 供 HealthSyncService 和 SwiftDataProgressStore 使用。

import Foundation
import SwiftData

@Model
final class RouteSelectionPeriod {
    var routeID: UUID
    var start: Date
    var end: Date?
    @Relationship(deleteRule: .cascade) var credits: [RouteDayCredit] = []

    init(routeID: UUID, start: Date) {
        self.routeID = routeID
        self.start = start
    }
}

/// 每个时段按固定 UTC 日分桶。切换时区不会改变已记账的区间。
@Model
final class RouteDayCredit {
    var day: Date
    var steps: Int
    var distance: Double

    init(day: Date, steps: Int, distance: Double) {
        self.day = day
        self.steps = steps
        self.distance = distance
    }
}
