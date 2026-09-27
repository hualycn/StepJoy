//
//  MainViewModelTests.swift
//  StepJoyTests
//
//  职责：全 Mock 依赖下验证线路切换、增量累加、节点庆祝。
//  依赖：MainViewModel、Mock 系列实现。
//  被谁使用：单元测试。
//

import SwiftData
import XCTest
@testable import StepJoy

@MainActor
final class MainViewModelTests: XCTestCase {

    /// 内存容器（必须由测试用例持有，原因见 TestModelContainer 的说明）。
    private var db: TestModelContainer!

    private func makeSUT(
        health: MockHealthDataProvider? = nil,
        store: MockProgressStore? = nil
    ) -> MainViewModel {
        // 内存容器提供 modelContext（仅 DailyStepRecord 缓存会写入）。
        db = try! TestModelContainer(models: [DailyStepRecord.self])
        return MainViewModel(
            healthProvider: health ?? MockHealthDataProvider(),
            routeProvider: MockRouteProvider(),
            store: store ?? MockProgressStore(),
            calculator: ProgressCalculator(),
            celebrationRules: [NodeCrossedRule()],
            modelContext: db.context
        )
    }

    func testSwitchRouteKeepsIndependentProgress() async {
        let health = MockHealthDataProvider()
        let store = MockProgressStore()
        let vm = makeSUT(health: health, store: store)
        await vm.loadAll()

        XCTAssertEqual(vm.routes.count, 2)
        // 首次使用不默认选线：需用户主动选择后才产生进度。
        XCTAssertNil(vm.currentRoute)

        let first = vm.routes[0]
        await vm.switchRoute(to: first)
        XCTAssertEqual(vm.currentRoute?.name, "环湖漫游")

        health.incrementSteps = 100
        await vm.syncFromHealth()
        XCTAssertEqual(vm.currentProgress?.totalSteps, 100)

        let second = vm.routes[1]
        // 切换时时间窗内没有新步数：切换前的增量应留在原线路，新线路保持 0。
        health.incrementSteps = 0
        await vm.switchRoute(to: second)
        XCTAssertEqual(vm.currentRoute?.name, "城市散步")
        XCTAssertEqual(vm.currentProgress?.totalSteps ?? 0, 0)

        await vm.switchRoute(to: first)
        XCTAssertEqual(vm.currentProgress?.totalSteps, 100)
    }

    func testSyncAccumulatesIncrement() async {
        let health = MockHealthDataProvider()
        health.incrementSteps = 200
        health.incrementDistance = 300
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.switchRoute(to: vm.routes[0])
        await vm.syncFromHealth()

        XCTAssertEqual(vm.currentProgress?.totalSteps, 200)
        XCTAssertEqual(vm.currentProgress?.totalDistance ?? 0, 300, accuracy: 0.001)
    }

    /// 回归：日均的分子是「最近 7 天」的合计，分母必须恒为 7。
    ///
    /// 曾经用「已安装天数 + 1」当分母，而 HealthKit 能读到安装之前的历史数据，
    /// 于是新装用户头几天的日均被放大最多 7 倍，「预计完成」严重偏乐观，
    /// 还和首页显示的日均互相矛盾。安装当天（本用例的 Mock 状态：installDate = 现在）
    /// 也必须除以 7。
    func testRecentAverageAlwaysDividesBySevenDays() async {
        let health = MockHealthDataProvider()
        // 最近 7 天合计 14 km（MockHealthDataProvider 不区分时间窗，直接返回该值）。
        health.totalDistance = 14_000
        let vm = makeSUT(health: health)

        await vm.loadAll()

        // 首启不读健康数据（等引导结束后统一同步），所以先显式同步一次再断言日均口径。
        await vm.syncFromHealth()

        XCTAssertEqual(vm.recentAvgDailyDistance, 2_000, accuracy: 0.001)
    }

    /// 「预计完成」与首页日均共用同一个 recentAvgDailyDistance。
    func testEstimatedCompletionUsesRecentAverage() async {
        let health = MockHealthDataProvider()
        health.totalDistance = 14_000
        health.incrementDistance = 7_000
        let vm = makeSUT(health: health)
        await vm.loadAll()
        let route = vm.routes[0]
        await vm.switchRoute(to: route)
        await vm.syncFromHealth()

        // 环湖漫游 60 km，已走 7 km → 剩余 53 km ÷ 2 km/天 = 26.5 → 27 天。
        let text = CompletionEstimator.text(
            remainingDistance: route.totalDistance - (vm.currentProgress?.totalDistance ?? 0),
            averageDailyDistance: vm.recentAvgDailyDistance
        )
        XCTAssertEqual(text, "27天")
    }

    func testCrossingNodeTriggersCelebration() async {
        let health = MockHealthDataProvider()
        health.incrementDistance = 12000
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.switchRoute(to: vm.routes[0])
        await vm.syncFromHealth()

        XCTAssertNotNil(vm.celebratedNode)
        XCTAssertEqual(vm.celebratedNode?.name, "樱花亭")
    }

    func testAuthorizationDeniedSetsFlag() async {
        let health = MockHealthDataProvider()
        health.shouldFailAuthorization = true
        let vm = makeSUT(health: health)
        await vm.loadAll()
        // 首启不自动请求授权（授权只在引导或首页「去授权」里触发），
        // 这里模拟用户点了授权并被拒绝，随后同步也应继续失败、标记不被误清。
        await vm.requestHealthAuthorization()
        await vm.syncFromHealth()

        XCTAssertTrue(vm.authorizationDenied)
    }

    /// 回归：跨天后健康数据还没更新时，不能把昨天的数字当成今天的。
    ///
    /// 场景：App 整夜留在前台、或回前台那次同步被在途同步挡掉，于是 00:05 打开时
    /// "今日步数"显示的还是昨天的 8,000。修复后跨天会立刻复位，并回到"今天还没读到"。
    func testRolloverClearsYesterdayValuesBeforeNewDayDataArrives() async {
        let health = MockHealthDataProvider()
        health.totalSteps = 8_000
        health.totalDistance = 6_000
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.syncFromHealth()
        XCTAssertEqual(vm.todaySteps, 8_000)
        XCTAssertTrue(vm.hasFreshTodayData)

        // 注入"明天"模拟跨天：今日值必须立刻清零，且标记回到"今天还没读到"。
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
        XCTAssertTrue(vm.rolloverTodayIfNeeded(now: tomorrow))
        XCTAssertEqual(vm.todaySteps, 0, "跨天后不能留着昨天的步数")
        XCTAssertEqual(vm.todayDistance, 0, accuracy: 0.001)
        XCTAssertFalse(vm.hasFreshTodayData, "没读到今天的数据时界面应给占位，而不是 0 或昨天的数字")
    }

    /// 回归：跨天后今天这次读取失败，也不能把昨天的数字放回界面。
    func testFailedTodayReadAfterRolloverKeepsPlaceholder() async {
        let health = MockHealthDataProvider()
        health.totalSteps = 8_000
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.syncFromHealth()

        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
        vm.rolloverTodayIfNeeded(now: tomorrow)
        // 健康数据仍未就绪（读取失败）：今日值保持清零 + 未读到状态。
        health.authorized = false
        await vm.syncFromHealth()

        XCTAssertEqual(vm.todaySteps, 0)
        XCTAssertFalse(vm.hasFreshTodayData)
    }

    /// 回归：授权恢复后要能自动复位。
    ///
    /// 场景（真机必现）：首次安装未授权 → 用户按引导去系统设置里打开健康权限 →
    /// 回 App 下拉刷新。此前只有点「去授权」才会清 `authorizationDenied`，
    /// 表现为"数据其实已经读到了，首页却一直挂着「还没读到健康数据」"，
    /// 且 `userSteps(on:)` 会把今天当成"没读到"，伙伴影子模式一并停摆。
    func testSuccessfulSyncClearsDeniedFlagAfterAuthorizationRestored() async {
        let health = MockHealthDataProvider()
        health.shouldFailAuthorization = true
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.requestHealthAuthorization()
        XCTAssertTrue(vm.authorizationDenied, "授权被拒时应置位降级标记")

        // 用户在系统设置里打开权限：授权请求不再失败、读取也能拿到数据。
        health.shouldFailAuthorization = false
        health.authorized = true
        health.totalSteps = 800
        health.incrementSteps = 800
        await vm.syncFromHealth()

        XCTAssertFalse(vm.authorizationDenied, "同步成功后必须撤掉降级卡")
        XCTAssertEqual(vm.todaySteps, 800, "今日步数应恢复读取")
        XCTAssertEqual(vm.userSteps(on: .now), 800, "今日步数不再被当成「没读到」")
    }

    func testRequestAuthorizationAgainTriggersDialogWhenUndetermined() async {
        let health = MockHealthDataProvider()
        health.authorizationUndetermined = true
        let vm = makeSUT(health: health)
        await vm.loadAll()

        let requested = await vm.requestAuthorizationAgain()

        XCTAssertTrue(requested)
        XCTAssertTrue(health.authorized)
    }

    func testRequestAuthorizationAgainNeedsSettingsWhenDecided() async {
        let health = MockHealthDataProvider()
        health.authorizationUndetermined = false
        let vm = makeSUT(health: health)
        await vm.loadAll()

        let requested = await vm.requestAuthorizationAgain()

        XCTAssertFalse(requested)
    }

    func testSuccessfulSyncStartsObserving() async {
        let health = MockHealthDataProvider()
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.syncFromHealth()

        XCTAssertTrue(health.isObserving)
    }

    func testStopObservingStopsProvider() async {
        let health = MockHealthDataProvider()
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.syncFromHealth()

        vm.stopObserving()
        XCTAssertFalse(health.isObserving)
    }

    func testObservedChangeTriggersDebouncedSyncOnce() async {
        let health = MockHealthDataProvider()
        let vm = makeSUT(health: health)
        await vm.loadAll()
        await vm.switchRoute(to: vm.routes[0])
        await vm.syncFromHealth()

        health.incrementSteps = 500
        health.incrementDistance = 900
        // 连续两次变化通知，去抖后应只同步一次（否则步数会累加成 1000）。
        health.simulateHealthDataChange()
        health.simulateHealthDataChange()

        let debounced = XCTestExpectation(description: "debounced sync finishes")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            debounced.fulfill()
        }
        await fulfillment(of: [debounced], timeout: 3)

        XCTAssertEqual(vm.currentProgress?.totalSteps, 500)
        XCTAssertEqual(vm.currentProgress?.totalDistance ?? 0, 900, accuracy: 0.001)
    }

    /// 回归：用户「重置线路进度」后必须清掉伙伴的超越基准。
    ///
    /// 用户回到起点后伙伴自然领先；如果沿用旧基准（上一次是自己领先），
    /// 下一次检测会把"伙伴本来就在前面"当成一次新超越，弹出"伙伴超过你"的误报。
    func testResetRouteProgressClearsCompanionOvertakeBaseline() async {
        db = try! TestModelContainer(models: [
            RouteNode.self,
            Route.self,
            RouteSegment.self,
            RouteProgress.self,
            Companion.self,
            CompanionRouteProgress.self,
            DailyStepRecord.self,
        ])
        let vm = MainViewModel(
            healthProvider: MockHealthDataProvider(),
            routeProvider: MockRouteProvider(),
            store: MockProgressStore(),
            calculator: ProgressCalculator(),
            celebrationRules: [NodeCrossedRule()],
            modelContext: db.context
        )

        let route = Route(name: "重置线路", totalDistance: 60_000)
        db.context.insert(route)
        let companion = Companion(
            name: "阿步",
            type: .fox,
            personality: .energetic,
            mode: .fixed,
            dailySteps: 6000
        )
        db.context.insert(companion)
        let progress = CompanionRouteProgress(
            totalSteps: 0,
            totalDistance: 8_000,
            updatedAt: .now,
            lastOvertakeLeader: .userOvertakes,
            companion: companion,
            route: route
        )
        db.context.insert(progress)
        db.context.saveAndLog()

        vm.currentRoute = route
        XCTAssertTrue(vm.resetCurrentRouteProgress())

        XCTAssertEqual(vm.currentProgress?.totalDistance ?? -1, 0, accuracy: 0.001)
        XCTAssertNil(progress.lastOvertakeLeaderRaw)
    }
}
