// 两类数据的独立同步位置和本次变化涉及的时间。
// 依赖 Foundation。日期只在本次同步期间存在。
// 供健康数据提供者和 HealthSyncService 交换信息。

import Foundation

struct HealthSyncAnchor: Equatable {
    var steps: Data?
    var distance: Data?
    static let empty = HealthSyncAnchor(steps: nil, distance: nil)
}

struct HealthChanges {
    let startDates: Set<Date>
    let anchor: HealthSyncAnchor
    // 只供正里程入账时分辨旅行日，不保存原始样本。
    var distanceDates: Set<Date> = []
}
