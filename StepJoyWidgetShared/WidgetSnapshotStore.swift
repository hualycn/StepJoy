//
//  WidgetSnapshotStore.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：App Group 里的快照读写（主 App 写、组件只读）。
//  依赖：Foundation、WidgetSnapshot。
//  被谁使用：WidgetRefresher（App 侧写入）、组件时间线（读取）、单元测试。
//
//  为什么用 UserDefaults 而不是文件：快照只有几 KB，UserDefaults 的写入是原子的、
//  不需要自己处理临时文件与并发写；App Group 的 suite 在两个进程间可见。
//  可测试性：所有读写都接受注入的 UserDefaults，单测传独立 suite，不依赖真实的 App Group。
//

import Foundation

/// 快照存储：主 App 写、组件读。
enum WidgetSnapshotStore {
    /// 主 App 与组件扩展共享的 App Group（两侧 entitlements 都必须声明）。
    static let appGroupID = "group.cn.hualy.app.StepJoy"
    /// 快照在 App Group 里的键。键名带版本：结构变更时直接换键，旧数据自然失效。
    static let snapshotKey = "widget.snapshot.v1"
    /// 刷新节流状态：上一次真正触发 WidgetKit 刷新时的步数、自然日与时刻。
    static let lastReloadAtKey = "widget.lastReloadAt"
    static let lastReloadStepsKey = "widget.lastReloadSteps"
    static let lastReloadDayKey = "widget.lastReloadDayStart"

    /// 真实的 App Group 存储。App Group 不可用（例如未开启能力、模拟器异常）时返回 nil，
    /// 此时组件退化为空态，而不是崩溃。
    static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// 写入快照。
    /// - Returns: 是否写入成功（App Group 不可用或编码失败时为 false）。
    @discardableResult
    static func save(_ snapshot: WidgetSnapshot, to defaults: UserDefaults? = WidgetSnapshotStore.sharedDefaults) -> Bool {
        guard let defaults, let data = try? encoder.encode(snapshot) else { return false }
        defaults.set(data, forKey: snapshotKey)
        return true
    }

    /// 读取快照。
    /// - Returns: 数据缺失、损坏或版本不匹配时返回 nil（组件走空态），绝不抛错。
    static func load(from defaults: UserDefaults? = WidgetSnapshotStore.sharedDefaults) -> WidgetSnapshot? {
        guard let defaults, let data = defaults.data(forKey: snapshotKey) else { return nil }
        guard let snapshot = try? decoder.decode(WidgetSnapshot.self, from: data) else { return nil }
        guard snapshot.version == WidgetSnapshot.currentVersion else { return nil }
        return snapshot
    }

    /// 清除快照（重置进度、退出登录等场景使用）。
    static func clear(in defaults: UserDefaults? = WidgetSnapshotStore.sharedDefaults) {
        defaults?.removeObject(forKey: snapshotKey)
    }

    // MARK: - 刷新节流状态

    /// 上一次真正触发 WidgetKit 刷新的状态。
    ///
    /// 为什么要单独记账、而不是拿"上一次写入的快照"比较：
    /// 快照每次同步都会重写，若用它当基准，走路时的小幅增长会被自身的覆盖"吃掉"，
    /// 累积到阈值也永远触发不了刷新。
    struct ReloadState: Equatable {
        var at: Date?
        var steps: Int?
        var dayStart: Date?
    }

    static func reloadState(in defaults: UserDefaults? = WidgetSnapshotStore.sharedDefaults) -> ReloadState {
        ReloadState(
            at: defaults?.object(forKey: lastReloadAtKey) as? Date,
            steps: defaults?.object(forKey: lastReloadStepsKey) as? Int,
            dayStart: defaults?.object(forKey: lastReloadDayKey) as? Date
        )
    }

    static func markReloaded(
        steps: Int,
        dayStart: Date,
        at date: Date,
        in defaults: UserDefaults? = WidgetSnapshotStore.sharedDefaults
    ) {
        defaults?.set(date, forKey: lastReloadAtKey)
        defaults?.set(steps, forKey: lastReloadStepsKey)
        defaults?.set(dayStart, forKey: lastReloadDayKey)
    }
}
