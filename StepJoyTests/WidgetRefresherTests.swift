//
//  WidgetRefresherTests.swift
//  StepJoyTests
//
//  职责：验证组件刷新节流：小步变化不刷、累积变化刷、超过时间窗刷、里程碑强制刷、跨天刷。
//  依赖：WidgetRefresher、WidgetSnapshotBuilder。
//  被谁使用：单元测试。
//
//  为什么重要：HealthKit 在走路时会频繁回调，如果每次都请求 WidgetKit 刷新，
//  会很快耗尽系统给的每日刷新额度，组件反而更久不更新。
//

import XCTest
@testable import StepJoy

@MainActor
final class WidgetRefresherTests: XCTestCase {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return calendar
    }

    private func makeStore() -> UserDefaults {
        let suite = "WidgetRefresherTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private let base = Date(timeIntervalSince1970: 1_790_000_000)

    private func input(steps: Int, at date: Date) -> WidgetSnapshotBuilder.Input {
        WidgetSnapshotBuilder.Input(now: date, dailyStepGoal: 6000, todaySteps: steps, calendar: calendar)
    }

    /// 第一次写入必须刷新（否则用户加完组件看不到任何数据）。
    func testFirstUpdateReloads() {
        let store = makeStore()
        var reloadCount = 0

        WidgetRefresher.update(input(steps: 100, at: base), defaults: store, reload: { reloadCount += 1 })

        XCTAssertEqual(reloadCount, 1)
        XCTAssertEqual(WidgetSnapshotStore.reloadState(in: store).steps, 100)
    }

    /// 时间窗内的小幅变化不刷新，也不重写快照：组件显示的就是"上次刷新时的数据"。
    func testSmallStepChangeWithinWindowDoesNotReload() {
        let store = makeStore()
        var reloadCount = 0

        WidgetRefresher.update(input(steps: 100, at: base), defaults: store, reload: { reloadCount += 1 })
        WidgetRefresher.update(input(steps: 300, at: base.addingTimeInterval(60)), defaults: store, reload: { reloadCount += 1 })

        XCTAssertEqual(reloadCount, 1)
        XCTAssertEqual(
            WidgetSnapshotStore.load(from: store)?.today.steps,
            100,
            "未触发刷新时保持上一次已写入的快照"
        )
    }

    /// 与上次"真正刷新时"的步数相比累积超过 250 步才刷新。
    func testAccumulatedStepChangeTriggersReload() {
        let store = makeStore()
        var reloadCount = 0

        WidgetRefresher.update(input(steps: 100, at: base), defaults: store, reload: { reloadCount += 1 })
        WidgetRefresher.update(input(steps: 200, at: base.addingTimeInterval(60)), defaults: store, reload: { reloadCount += 1 })
        WidgetRefresher.update(input(steps: 400, at: base.addingTimeInterval(120)), defaults: store, reload: { reloadCount += 1 })

        XCTAssertEqual(reloadCount, 2)
    }

    /// 距上次刷新超过 10 分钟：即使没怎么走路也刷新一次（时间本身就是理由）。
    func testTimeWindowTriggersReload() {
        let store = makeStore()
        var reloadCount = 0

        WidgetRefresher.update(input(steps: 100, at: base), defaults: store, reload: { reloadCount += 1 })
        WidgetRefresher.update(
            input(steps: 110, at: base.addingTimeInterval(WidgetRefresher.minimumInterval + 1)),
            defaults: store,
            reload: { reloadCount += 1 }
        )

        XCTAssertEqual(reloadCount, 2)
    }

    /// 里程碑（到达节点、走完线路、被超越）必须立刻刷新。
    func testForceAlwaysReloads() {
        let store = makeStore()
        var reloadCount = 0

        WidgetRefresher.update(input(steps: 100, at: base), defaults: store, reload: { reloadCount += 1 })
        WidgetRefresher.update(input(steps: 100, at: base.addingTimeInterval(1)), force: true, defaults: store, reload: { reloadCount += 1 })

        XCTAssertEqual(reloadCount, 2)
    }

    /// 跨天后的第一次同步：昨天步数与今天无关，必须刷新。
    func testNewDayTriggersReload() {
        let store = makeStore()
        var reloadCount = 0

        WidgetRefresher.update(input(steps: 5000, at: base), defaults: store, reload: { reloadCount += 1 })
        let nextDay = calendar.date(byAdding: .day, value: 1, to: base)!
        WidgetRefresher.update(input(steps: 10, at: nextDay), defaults: store, reload: { reloadCount += 1 })

        XCTAssertEqual(reloadCount, 2)
    }
}
