//
//  WidgetRefresher.swift
//  StepJoy（仅 App target）
//
//  职责：写入组件快照，并按节流规则触发 WidgetKit 刷新。
//  依赖：WidgetKit、WidgetSnapshotBuilder、WidgetSnapshotStore。
//  被谁使用：RootTabView（同步收尾、切换线路、换伙伴、改目标、说明页开关）、单元测试。
//
//  节流口径（见 docs/桌面组件功能方案.md 6.3）：
//  - 普通同步：步数较上次刷新变化 ≥ 250 步，或距上次刷新 ≥ 10 分钟才刷新；
//  - 里程碑（节点到达 / 线路完成 / 被超越 / 切线路 / 换伙伴 / 改目标）：立即刷新。
//  WidgetKit 每天的刷新额度有限，走路时每几百毫秒同步一次数据，不能每次都请求刷新。
//

import Foundation
import WidgetKit

/// 组件快照写入与刷新。
@MainActor
enum WidgetRefresher {
    /// 触发刷新的最小步数变化。
    static let minimumStepDelta = 250
    /// 触发刷新的最小时间间隔（秒）。
    static let minimumInterval: TimeInterval = 10 * 60

    /// 组装快照 → 写入 App Group → 按需刷新组件。
    ///
    /// - Parameters:
    ///   - input: 快照输入（由调用方从 MainViewModel 与 SwiftData 取出）。
    ///   - force: true 表示跳过节流立即刷新（里程碑场景）。
    ///   - defaults: 存储位置，测试可注入独立 suite。
    ///   - reload: 刷新动作，默认调用 WidgetKit；测试可注入闭包统计刷新次数。
    ///
    /// 写入策略：**只在真正刷新时写快照**。组件渲染的永远是"上次刷新时的数据"，
    /// 未触发刷新的同步没必要反复写 App Group（走路时 HealthKit 回调很频繁，
    /// 每次都写会白白消耗磁盘与跨进程同步开销）。这样子"快照的 generatedAt"
    /// 也恰好等于"组件上显示的数据时间"，陈旧提示不会说谎。
    @discardableResult
    static func update(
        _ input: WidgetSnapshotBuilder.Input,
        force: Bool = false,
        defaults: UserDefaults? = WidgetSnapshotStore.sharedDefaults,
        reload: (() -> Void)? = nil
    ) -> WidgetSnapshot {
        let snapshot = WidgetSnapshotBuilder.make(input)

        let state = WidgetSnapshotStore.reloadState(in: defaults)
        if shouldReload(snapshot: snapshot, state: state, force: force, calendar: input.calendar) {
            WidgetSnapshotStore.save(snapshot, to: defaults)
            WidgetSnapshotStore.markReloaded(
                steps: snapshot.today.steps,
                dayStart: snapshot.dayStart,
                at: input.now,
                in: defaults
            )
            if let reload {
                reload()
            } else {
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        return snapshot
    }

    /// 是否应该请求 WidgetKit 刷新（纯函数，便于单测）。
    static func shouldReload(
        snapshot: WidgetSnapshot,
        state: WidgetSnapshotStore.ReloadState,
        force: Bool,
        calendar: Calendar = .current
    ) -> Bool {
        if force { return true }
        // 从没刷新过（首次安装、App Group 被清理）：先刷一次让组件有数据。
        guard let lastAt = state.at, let lastDay = state.dayStart else { return true }
        // 跨天后的第一次同步：昨天步数与今天无关，必须刷新。
        guard calendar.isDate(lastDay, inSameDayAs: snapshot.dayStart) else { return true }
        if snapshot.generatedAt.timeIntervalSince(lastAt) >= minimumInterval { return true }
        return abs(snapshot.today.steps - (state.steps ?? 0)) >= minimumStepDelta
    }
}
