//
//  WidgetSnapshotStoreTests.swift
//  StepJoyTests
//
//  职责：验证组件快照的本地读写：往返一致、坏数据不崩、版本不匹配丢弃。
//  依赖：WidgetSnapshotStore、WidgetSnapshot。
//  被谁使用：单元测试。
//
//  工程里最怕的是"组件读到一半的数据崩掉"——扩展崩溃用户只会看到组件空白，
//  很难排查，所以存储层必须把所有异常都收敛成返回 nil。
//

import XCTest
@testable import StepJoy

/// 共享层在 App target 里是 MainActor 隔离的（工程默认隔离），测试同样标注，
/// 避免 Swift 6 模式下把"隔离的 Codable 一致性"用在非隔离上下文。
@MainActor
final class WidgetSnapshotStoreTests: XCTestCase {

    private func makeStore() -> (defaults: UserDefaults, suite: String) {
        let suite = "WidgetSnapshotStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (defaults, suite)
    }

    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func sampleSnapshot() -> WidgetSnapshot {
        WidgetSnapshotBuilder.make(
            .init(
                now: now,
                dailyStepGoal: 6000,
                todaySteps: 7412,
                todayDistance: 5400,
                todayCalories: 268,
                todayActiveMinutes: 32
            )
        )
    }

    func testSaveAndLoadRoundTrip() {
        let store = makeStore()
        let snapshot = sampleSnapshot()

        XCTAssertTrue(WidgetSnapshotStore.save(snapshot, to: store.defaults))
        let loaded = WidgetSnapshotStore.load(from: store.defaults)

        XCTAssertEqual(loaded, snapshot)
        XCTAssertEqual(loaded?.today.steps, 7412)
        XCTAssertEqual(loaded?.today.kcal ?? 0, 268, accuracy: 0.001)
    }

    func testMissingSnapshotReturnsNil() {
        let store = makeStore()
        XCTAssertNil(WidgetSnapshotStore.load(from: store.defaults))
    }

    /// 版本不匹配：旧结构直接丢弃，组件退化为空态，而不是拿着缺字段的数据渲染。
    func testVersionMismatchReturnsNil() throws {
        let store = makeStore()
        var snapshot = sampleSnapshot()
        snapshot.version = 999

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        store.defaults.set(try encoder.encode(snapshot), forKey: WidgetSnapshotStore.snapshotKey)

        XCTAssertNil(WidgetSnapshotStore.load(from: store.defaults))
    }

    /// 数据损坏（写到一半、被别的版本覆盖）：返回 nil，不抛错。
    func testCorruptedDataReturnsNil() {
        let store = makeStore()
        store.defaults.set(Data("not-a-json".utf8), forKey: WidgetSnapshotStore.snapshotKey)
        XCTAssertNil(WidgetSnapshotStore.load(from: store.defaults))
    }

    /// App Group 不可用（能力未开启、容器异常）时读写都安全降级。
    func testUnavailableAppGroupIsSafe() {
        XCTAssertFalse(WidgetSnapshotStore.save(sampleSnapshot(), to: nil))
        XCTAssertNil(WidgetSnapshotStore.load(from: nil))
        WidgetSnapshotStore.clear(in: nil)
        XCTAssertEqual(WidgetSnapshotStore.reloadState(in: nil), WidgetSnapshotStore.ReloadState())
    }

    func testClearRemovesSnapshot() {
        let store = makeStore()
        XCTAssertTrue(WidgetSnapshotStore.save(sampleSnapshot(), to: store.defaults))
        WidgetSnapshotStore.clear(in: store.defaults)
        XCTAssertNil(WidgetSnapshotStore.load(from: store.defaults))
    }

    func testReloadStateRoundTrip() {
        let store = makeStore()
        let dayStart = Calendar.current.startOfDay(for: now)

        WidgetSnapshotStore.markReloaded(steps: 1234, dayStart: dayStart, at: now, in: store.defaults)
        let state = WidgetSnapshotStore.reloadState(in: store.defaults)

        XCTAssertEqual(state.steps, 1234)
        XCTAssertEqual(state.at, now)
        XCTAssertEqual(state.dayStart, dayStart)
    }
}
