//
//  WidgetRefresher.swift
//  StepJoy（仅 App target）
//
//  职责：写入组件快照，并按节流规则触发 WidgetKit 刷新。
//  依赖：WidgetKit、WidgetSnapshotBuilder、WidgetSnapshotStore。
//  被谁使用：RootTabView（同步收尾、切换线路、换伙伴、改目标、说明页开关）、单元测试。
//
//  写入与刷新是两件事（2026-09 修正）：
//  - **写快照**：每次同步都写。快照只是 App Group 里的几 KB JSON，写它不占 WidgetKit 额度；
//    不写才会出现"组件任何一次自然刷新读到的都是旧数据"——
//    表现为组件步数/线路进度长期比 App 少一截。
//  - **请求刷新**（消耗系统额度）：步数较上次刷新变化 ≥ 250 步，或距上次刷新 ≥ 10 分钟才请求；
//    里程碑（节点到达 / 线路完成 / 被超越 / 切线路 / 换伙伴 / 改目标 / 用户主动打开 App）立即请求。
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

    static func update(_ input: WidgetSnapshotBuilder.Input, force: Bool = false) {
        guard !AppDiagnostics.isStorageDegraded, !AppEnvironment.isTesting else { return }
        update(input, force: force, defaults: WidgetSnapshotStore.sharedDefaults)
    }

    /// 组装快照 → 写入 App Group → 按需请求 WidgetKit 刷新。
    ///
    /// - Parameters:
    ///   - input: 快照输入（由调用方从 MainViewModel 与 SwiftData 取出）。
    ///   - force: true 表示跳过节流立即刷新（里程碑场景）。
    ///   - defaults: 存储位置，测试可注入独立 suite。
    ///   - reload: 刷新动作，默认调用 WidgetKit；测试可注入闭包统计刷新次数。
    ///
    /// 写入策略：**每次同步都写快照，只有通过节流才请求刷新**。
    ///
    /// 之前是"只在真正刷新时写快照"，本意是省掉未刷新时的重复写入，但代价是：
    /// 组件在两次刷新之间看到的永远是旧数据，而组件自身日内的兜底刷新只有次日 00:05，
    /// 一旦 WidgetKit 因每日额度把刷新请求延后，组件就会长期停在旧数据上
    /// （表现为步数与线路进度持续比 App 少一截）。
    ///
    /// 现在写快照不再有门槛：这样**任何一次自然刷新**（系统调度、跨天、下一次成功请求）
    /// 都能读到最新数据；节流只用来决定"要不要额外请求一次刷新"。
    /// 快照里的 `generatedAt` 仍是生成时刻，与它携带的数据一一对应，陈旧提示不会说谎。
    @discardableResult
    static func update(
        _ input: WidgetSnapshotBuilder.Input,
        force: Bool = false,
        defaults: UserDefaults?,
        reload: (() -> Void)? = nil
    ) -> WidgetSnapshot {
        let snapshot = WidgetSnapshotBuilder.make(input)

        // 1. 每次都写快照：保证组件无论何时重新生成时间线，读到的都是最新数据。
        WidgetSnapshotStore.save(snapshot, to: defaults)

        // 2. 只有通过节流才请求刷新（消耗 WidgetKit 每日额度）。
        let state = WidgetSnapshotStore.reloadState(in: defaults)
        if shouldReload(snapshot: snapshot, state: state, force: force, calendar: input.calendar) {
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
