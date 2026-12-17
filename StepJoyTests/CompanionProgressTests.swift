//
//  CompanionProgressTests.swift
//  StepJoyTests
//
//  职责：验证「伙伴进度」模型——位置 + 今日实际运动 + 今日目标段 + 结算 settle 的全部口径：
//       切入即起算、重算取差（幂等）、跨天逐日结清、手动调整不产生事件、终点停走、
//       换形象继承位置、影子模式无数据当天休息与数据到齐后重结算。
//  依赖：Companion、CompanionRouteProgress、CompanionProgressCalculator、CompanionProgressService、
//       SwiftData in-memory 容器。
//  被谁使用：单元测试。
//

import XCTest
import SwiftData
@testable import StepJoy

@MainActor
final class CompanionProgressTests: XCTestCase {

    private let calculator = CompanionProgressCalculator()
    private let service = CompanionProgressService()

    func testPositionSliderRoundsToHundredMetersAndReachesExactEnd() {
        let distance = CompanionPositionSheet.sliderDistance(fraction:total:)
        XCTAssertEqual(distance(0.5, 2_140_000), 1_070_000)
        XCTAssertEqual(distance(0.149, 1_000), 100)
        XCTAssertEqual(distance(0.151, 1_000), 200)
        XCTAssertEqual(distance(1, 1_025), 1_025)
        XCTAssertEqual(distance(0.999, 975), 975)
        XCTAssertEqual(distance(-1, 1_000), 0)
        XCTAssertEqual(distance(2, 1_000), 1_000)
        XCTAssertEqual(distance(0.5, 0), 0)
    }

    // MARK: - 测试脚手架

    /// 内存容器（必须由测试用例持有，原因见 TestModelContainer 的说明）。
    private var db: TestModelContainer!

    private func makeContext() throws -> ModelContext {
        db = try TestModelContainer(models: [
            RouteNode.self,
            Route.self,
            RouteSegment.self,
            RouteProgress.self,
            AppState.self,
            Companion.self,
            CompanionRouteProgress.self,
            OvertakeEvent.self,
            CompanionDiary.self,
        ])
        return db.context
    }

    private func makeCompanion(
        dailySteps: Int = 6000,
        mode: CompanionMode = .fixed,
        type: CompanionType = .fox,
        personality: CompanionPersonality = .energetic
    ) -> Companion {
        Companion(
            name: type.displayName,
            type: type,
            personality: personality,
            mode: mode,
            dailySteps: dailySteps
        )
    }

    private func makeRoute(name: String, totalDistance: Double = 48_000) -> Route {
        Route(name: name, totalDistance: totalDistance)
    }

    /// 带节点的线路：节点的 `distanceFromStart` 即节点在全程上的里程。
    @discardableResult
    private func makeRoute(
        name: String,
        totalDistance: Double,
        nodeDistances: [Double],
        context: ModelContext
    ) -> Route {
        let route = Route(name: name, totalDistance: totalDistance)
        context.insert(route)
        for (index, distance) in nodeDistances.enumerated() {
            let node = RouteNode(name: "节点\(index + 1)")
            context.insert(node)
            context.insert(
                RouteSegment(order: index, distanceFromStart: distance, route: route, node: node)
            )
        }
        context.saveAndLog()
        return route
    }

    /// 相对今天的某一天（本地时区）。
    private func day(offset: Int, hour: Int, minute: Int = 0) -> Date {
        let calendar = Calendar.current
        let shifted = calendar.date(byAdding: .day, value: offset, to: .now) ?? .now
        let dayStart = calendar.startOfDay(for: shifted)
        return calendar.date(byAdding: DateComponents(hour: hour, minute: minute), to: dayStart) ?? dayStart
    }

    /// 今天的某个时刻。
    private func today(hour: Int, minute: Int = 0) -> Date {
        day(offset: 0, hour: hour, minute: minute)
    }

    /// 若干步对应的整日距离（米）。
    private func meters(steps: Int) -> Double {
        Double(steps) * CompanionProgressCalculator.metersPerStep
    }

    /// 活跃窗口内的时长比例：hours / 16。
    private func ratio(hours: Double) -> Double {
        hours / 16
    }

    // MARK: - 位置读取：不再按时间投影

    /// 新建线路记录时从 0 开始，且今日量只从切入时刻起算（不补当天已经过去的时间）。
    func testFreshRouteStartsAtZeroAndAccruesFromCutIn() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "全新线路")
        context.insert(companion)
        context.insert(route)

        let cutIn = today(hour: 18)
        let progress = service.ensureProgress(companion: companion, route: route, context: context, now: cutIn)
        service.settle(context: context, companion: companion, route: route, now: cutIn)

        XCTAssertEqual(progress.totalDistance, 0, accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, 0, accuracy: 0.001)

        // 18:00 → 20:00 记 2/16 天的量。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 20))
        XCTAssertEqual(progress.totalDistance, meters(steps: 6000) * ratio(hours: 2), accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, meters(steps: 6000) * ratio(hours: 2), accuracy: 0.001)
    }

    /// 该线路上还没有伙伴的进度记录（尚未起步）时，位置为 0。
    func testRouteWithoutCompanionProgressIsZero() {
        let companion = makeCompanion()
        let route = makeRoute(name: "新线路")

        XCTAssertEqual(calculator.currentDistance(routeProgress: nil, route: route), 0, accuracy: 0.001)
        XCTAssertEqual(
            calculator.currentDistance(
                routeProgress: CompanionRouteProgress(companion: companion, route: route),
                route: route
            ),
            0,
            accuracy: 0.001
        )
    }

    /// 位置只读落库值：隔多久没结算都不会被时间投影放大。
    func testCurrentDistanceReturnsStoredPositionWithoutProjection() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        let progress = CompanionRouteProgress(
            totalDistance: 3_000,
            updatedAt: day(offset: -3, hour: 12),
            settledAt: day(offset: -3, hour: 12),
            companion: companion,
            route: route
        )
        context.insert(progress)
        context.saveAndLog()

        XCTAssertEqual(calculator.currentDistance(routeProgress: progress, route: route), 3_000, accuracy: 0.001)
        XCTAssertEqual(service.currentDistance(routeProgress: progress, route: route), 3_000, accuracy: 0.001)
    }

    /// 每条线路的进度互相独立。
    func testDistanceIsIndependentPerRoute() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let routeA = makeRoute(name: "线路A")
        let routeB = makeRoute(name: "线路B")
        context.insert(companion)
        context.insert(routeA)
        context.insert(routeB)

        let progressA = service.ensureProgress(companion: companion, route: routeA, context: context, now: today(hour: 8))
        progressA.totalDistance = 20_000
        context.saveAndLog()

        let progressB = service.ensureProgress(companion: companion, route: routeB, context: context, now: today(hour: 8))

        XCTAssertEqual(service.currentDistance(routeProgress: progressB, route: routeB), 0, accuracy: 1)
        XCTAssertEqual(service.currentDistance(routeProgress: progressA, route: routeA), 20_000, accuracy: 1)
    }

    // MARK: - 结算幂等

    /// 同一时刻重复结算不会重复累加（"重算取差"保证天然幂等）。
    func testSettleIsIdempotent() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        let progress = service.ensureProgress(companion: companion, route: route, context: context, now: today(hour: 8))
        let noon = today(hour: 12)
        service.settle(context: context, companion: companion, route: route, now: noon)
        let position = progress.totalDistance
        let todayMovement = progress.todayMovement

        service.settle(context: context, companion: companion, route: route, now: noon)
        service.settle(context: context, companion: companion, route: route, now: noon)

        XCTAssertEqual(progress.totalDistance, position, accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, todayMovement, accuracy: 0.001)
        XCTAssertEqual(position, meters(steps: 6000) * ratio(hours: 4), accuracy: 0.001)
    }

    // MARK: - 手动调整位置

    /// 平齐 / 回到起点 / 微调：先结算，再只写位置——今日数据保持不变。
    func testUpdatePositionKeepsTodayFigures() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        let progress = service.ensureProgress(companion: companion, route: route, context: context, now: today(hour: 8))
        let noon = today(hour: 12)
        service.settle(context: context, companion: companion, route: route, now: noon)

        let todayDistance = progress.todayMovement
        XCTAssertEqual(todayDistance, meters(steps: 6000) * ratio(hours: 4), accuracy: 0.001)

        // 和我平齐（前进）
        service.updatePosition(context: context, companion: companion, route: route, displayDistance: 10_000, now: noon)
        XCTAssertEqual(progress.totalDistance, 10_000, accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, todayDistance, accuracy: 0.001)

        // 回到起点
        service.updatePosition(context: context, companion: companion, route: route, displayDistance: 0, now: noon)
        XCTAssertEqual(progress.totalDistance, 0, accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, todayDistance, accuracy: 0.001)

        // 微调
        service.updatePosition(context: context, companion: companion, route: route, displayDistance: 4_321, now: noon)
        XCTAssertEqual(progress.totalDistance, 4_321, accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, todayDistance, accuracy: 0.001)
    }

    /// 手动调整不产生任何事件：超越基准置 nil 静默重建、节点基准单调不回退（也不补发日记）。
    func testManualAdjustmentProducesNoEventsAndNodeBaselineNeverGoesBack() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(
            name: "多节点线路",
            totalDistance: 48_000,
            nodeDistances: [0, 12_000, 24_000, 36_000, 48_000],
            context: context
        )
        context.insert(companion)
        context.saveAndLog()

        let progress = service.ensureProgress(companion: companion, route: route, context: context, now: today(hour: 6))
        progress.lastOvertakeLeader = .userOvertakes
        context.saveAndLog()

        // 手动前进越过 2 个节点：节点基准跟到当前位置，但不生成任何日记/提醒。
        service.updatePosition(
            context: context,
            companion: companion,
            route: route,
            displayDistance: 25_000,
            now: today(hour: 12)
        )
        XCTAssertEqual(progress.lastReachedNodeIndex, 2)
        XCTAssertNil(progress.lastOvertakeLeaderRaw)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CompanionDiary>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<OvertakeEvent>()).count, 0)

        // 调整后基准已清空：下一次判定只重新建立基准，不发生"伙伴超过你"。
        let event = service.detectOvertakeAndGenerateDiary(
            context: context,
            companion: companion,
            route: route,
            userDistance: 0,
            companionDistance: 25_000
        )
        XCTAssertNil(event)
        XCTAssertEqual(progress.lastOvertakeLeader, .companionOvertakes)
        XCTAssertEqual(try context.fetch(FetchDescriptor<OvertakeEvent>()).count, 0)

        // 再手动回到起点：节点基准不回退，也不会补发被跳过的节点日记。
        service.updatePosition(
            context: context,
            companion: companion,
            route: route,
            displayDistance: 0,
            now: today(hour: 12)
        )
        XCTAssertEqual(progress.lastReachedNodeIndex, 2)
        XCTAssertEqual(progress.totalDistance, 0, accuracy: 0.001)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CompanionDiary>()).count, 0)
        XCTAssertNil(
            service.checkNodeProgress(context: context, companion: companion, route: route, companionDistance: 0)
        )
        XCTAssertEqual(try context.fetch(FetchDescriptor<CompanionDiary>()).count, 0)
    }

    // MARK: - 跨天

    /// 23:50 结算（当天已结满）后跨过零点：不重复补、也不丢当天已经补齐的部分；
    /// 跨零点后再调整位置，今日从新一天重新起算。
    func testSettleBeforeMidnightThenAdjustAfterMidnight() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        let progress = service.ensureProgress(
            companion: companion,
            route: route,
            context: context,
            now: day(offset: -1, hour: 6)
        )
        // 昨天 23:50：当天 6:00–22:00 已整日结满。
        service.settle(context: context, companion: companion, route: route, now: day(offset: -1, hour: 23, minute: 50))
        XCTAssertEqual(progress.totalDistance, meters(steps: 6000), accuracy: 0.001)

        // 今天 00:10：跨天结清（23:50 → 00:00 不在活跃窗口，因此不再补），今日量归零。
        let afterMidnight = today(hour: 0, minute: 10)
        service.settle(context: context, companion: companion, route: route, now: afterMidnight)
        XCTAssertEqual(progress.totalDistance, meters(steps: 6000), accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, 0, accuracy: 0.001)
        // 今天 6:00 之前也按今天 6:00 起算，白天不会白走。
        XCTAssertEqual(progress.daySegmentStart, today(hour: 6))

        // 跨零点后调整位置：今日数据不变（此时为 0），之后从 6:00 起正常推进。
        service.updatePosition(
            context: context,
            companion: companion,
            route: route,
            displayDistance: 5_000,
            now: afterMidnight
        )
        XCTAssertEqual(progress.totalDistance, 5_000, accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, 0, accuracy: 0.001)

        service.settle(context: context, companion: companion, route: route, now: today(hour: 8))
        XCTAssertEqual(progress.todayMovement, meters(steps: 6000) * ratio(hours: 2), accuracy: 0.001)
        XCTAssertEqual(progress.totalDistance, 5_000 + meters(steps: 6000) * ratio(hours: 2), accuracy: 0.001)
    }

    /// 同一条线路几天没结算：跨天只补"实际发生"的活跃时段，逐日结清。
    func testCrossDayBackfillCreditsActiveWindowsOnly() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        let progress = service.ensureProgress(
            companion: companion,
            route: route,
            context: context,
            now: day(offset: -3, hour: 10)
        )
        service.settle(context: context, companion: companion, route: route, now: day(offset: -3, hour: 10))
        // 切入当刻从 0 开始（今日段从切入时刻起算）。
        XCTAssertEqual(progress.totalDistance, 0, accuracy: 0.001)

        // 今天 05:00（活跃窗口之前）结算：补齐 [3 天前 10:00, 今天 0 点)
        // = 3 天前 10:00–22:00（12h）+ 2 个整天 = 2.75 天；今天按 6:00 起算，此刻还没有量。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 5))
        XCTAssertEqual(progress.totalDistance, meters(steps: 6000) * (2 + ratio(hours: 12)), accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, 0, accuracy: 0.001)
        XCTAssertEqual(progress.daySegmentStart, today(hour: 6))

        // 今天 10:00：今天的今日段已推进 4 小时。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 10))
        XCTAssertEqual(
            progress.totalDistance,
            meters(steps: 6000) * (2 + ratio(hours: 12) + ratio(hours: 4)),
            accuracy: 0.001
        )
        XCTAssertEqual(progress.todayMovement, meters(steps: 6000) * ratio(hours: 4), accuracy: 0.001)
    }

    /// 回归：跨天结算发生在 6:00 之后时，今天的量仍从当天 6:00 起算。
    ///
    /// 线上表现：当天第一次打开 App 是 07:20，08:10 看伙伴页只显示约 310 步
    /// （按 07:20→08:10 的 50 分钟算）；正确口径是 6:00→08:10 的 130 分钟
    /// （目标 6000 → 6000 × 130/960 ≈ 813 步）。
    func testCrossDaySettleAfterSixAMCreditsFromSixAM() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        // 昨天 20:00 切入（切入即起算），23:50 结算：昨天只计入 20:00–22:00 这 2 小时。
        let progress = service.ensureProgress(
            companion: companion,
            route: route,
            context: context,
            now: day(offset: -1, hour: 20)
        )
        service.settle(
            context: context,
            companion: companion,
            route: route,
            now: day(offset: -1, hour: 23, minute: 50)
        )
        let yesterdayCredited = meters(steps: 6000) * ratio(hours: 2)
        XCTAssertEqual(progress.totalDistance, yesterdayCredited, accuracy: 0.001)

        // 今天 08:10 才第一次结算：今天的量必须从 6:00 起算，而不是从此刻起算。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 8, minute: 10))
        let todayCredited = meters(steps: 6000) * ratio(hours: 130.0 / 60)
        XCTAssertEqual(progress.daySegmentStart, today(hour: 6))
        XCTAssertEqual(progress.todayMovement, todayCredited, accuracy: 0.001)
        XCTAssertEqual(progress.totalDistance, yesterdayCredited + todayCredited, accuracy: 0.001)
        // 界面显示 = round(今日量 / 0.7)：813 步（改之前是 310 步左右）。
        XCTAssertEqual(Int(((progress.todayMovement) / 0.7).rounded()), 813)
    }

    /// 一整天没打开 App、晚上才打开：接受"一次性补上 6:00→现在"的跳变。
    ///
    /// 这是与「跨天补历史几天」同一条取舍：伙伴在 6:00–22:00 匀速推进，
    /// 不应该因为用户没打开 App 就少走一段。
    func testCrossDayFirstSettleInEveningCreditsWholeElapsedWindow() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        // 昨天 6:00 切入并结满整天（16 小时）。
        let progress = service.ensureProgress(
            companion: companion,
            route: route,
            context: context,
            now: day(offset: -1, hour: 6)
        )
        service.settle(
            context: context,
            companion: companion,
            route: route,
            now: day(offset: -1, hour: 23, minute: 50)
        )
        XCTAssertEqual(progress.totalDistance, meters(steps: 6000), accuracy: 0.001)

        // 今天 20:00 才第一次结算：今天 6:00–20:00（14 小时）一次性补上。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 20))
        let todayCredited = meters(steps: 6000) * ratio(hours: 14)
        XCTAssertEqual(progress.daySegmentStart, today(hour: 6))
        XCTAssertEqual(progress.todayMovement, todayCredited, accuracy: 0.001)
        XCTAssertEqual(progress.totalDistance, meters(steps: 6000) + todayCredited, accuracy: 0.001)
    }

    /// 切走线路冻结、隔 6 天回来不白走：回来时位置原样保留，且当天只从切入时刻起算。
    func testRouteSwitchFreezesAndResumesWithoutBackfill() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        let progress = service.ensureProgress(companion: companion, route: route, context: context, now: day(offset: -6, hour: 10))
        service.settle(context: context, companion: companion, route: route, now: day(offset: -6, hour: 12))
        let frozenPosition = progress.totalDistance
        XCTAssertEqual(frozenPosition, meters(steps: 6000) * ratio(hours: 2), accuracy: 0.001)

        // 6 天后切回：冻结期间不补（切入时 settledAt = now），但位置不丢。
        service.start(companion: companion, route: route, context: context, now: today(hour: 12))
        XCTAssertEqual(progress.totalDistance, frozenPosition, accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, 0, accuracy: 0.001)
        XCTAssertEqual(progress.settledAt, today(hour: 12))

        // 当天只从 12:00 起算：14:00 记 2 小时的量。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 14))
        XCTAssertEqual(
            progress.totalDistance,
            frozenPosition + meters(steps: 6000) * ratio(hours: 2),
            accuracy: 0.001
        )
    }

    // MARK: - 改目标 / 换模式

    /// 回归：换伙伴/改强度后，今日目标必须**当场**就是新值。
    ///
    /// 曾经只把今日段"标记为待解析"，落库的 todayTargetSteps 仍留着上一位伙伴的值，
    /// 于是伙伴页在下一次结算之前显示的还是旧目标，看起来像"换了伙伴但目标没变"。
    func testCompanionSwitchImmediatelyResolvesNewTarget() throws {
        let context = try makeContext()
        let route = makeRoute(name: "线路")
        context.insert(route)

        let fox = makeCompanion(dailySteps: 6000)
        context.insert(fox)
        let state = AppState(installDate: .now, currentCompanion: fox)
        context.insert(state)
        context.saveAndLog()

        let noon = today(hour: 12)
        _ = service.ensureProgress(companion: fox, route: route, context: context, now: today(hour: 8))
        service.settle(context: context, companion: fox, route: route, now: noon)

        // 换成团团，并把强度改成 12,000。
        let bear = Companion(
            name: CompanionType.bear.displayName,
            type: .bear,
            personality: .energetic,
            mode: .fixed,
            dailySteps: 12_000
        )
        let activated = service.activate(
            candidate: bear,
            existingCompanions: [fox],
            appState: state,
            context: context,
            route: route,
            now: noon
        )

        let record = service.progress(companion: activated, route: route, context: context)
        // 今日目标当场就是新值（不是上一位伙伴的 6,000）。
        XCTAssertEqual(record?.todayTargetSteps, 12_000)
        XCTAssertEqual(record?.todayTargetResolved, true)
        // 换目标不产生位置跳变：上午 8:00–12:00 按旧强度已计入的 4 小时保留。
        XCTAssertEqual(record?.totalDistance ?? 0, meters(steps: 6000) * ratio(hours: 4), accuracy: 0.001)
        XCTAssertEqual(record?.todayMovement ?? -1, meters(steps: 6000) * ratio(hours: 4), accuracy: 0.001)

        // 之后按新强度推进：12:00→13:00 记新强度 1 小时的量。
        service.settle(context: context, companion: activated, route: route, now: today(hour: 13))
        XCTAssertEqual(
            record?.totalDistance ?? 0,
            meters(steps: 6000) * ratio(hours: 4) + meters(steps: 12_000) * ratio(hours: 1),
            accuracy: 0.001
        )
    }

    /// 同一天里切走再切回：离开的那段时间不回填（冻结），已计入的部分保留，
    /// 今日量只从切回时刻接着算。
    func testSameDayRouteSwitchFreezesAwayWindow() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        // 06:00 切入，12:00 切走前结算（冻结在当下）。
        let progress = service.ensureProgress(companion: companion, route: route, context: context, now: today(hour: 6))
        service.settle(context: context, companion: companion, route: route, now: today(hour: 12))
        let frozenPosition = progress.totalDistance
        let frozenToday = progress.todayMovement
        XCTAssertEqual(frozenPosition, meters(steps: 6000) * ratio(hours: 6), accuracy: 0.001)

        // 14:00 切回：数据一动不动，今日段从切回时刻重新起算。
        service.start(companion: companion, route: route, context: context, now: today(hour: 14))
        XCTAssertEqual(progress.totalDistance, frozenPosition, accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, frozenToday, accuracy: 0.001)
        XCTAssertEqual(progress.daySegmentStart, today(hour: 14))

        // 16:00：只补 14:00→16:00 这 2 小时，12:00→14:00 的离开窗口不计。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 16))
        XCTAssertEqual(
            progress.totalDistance,
            frozenPosition + meters(steps: 6000) * ratio(hours: 2),
            accuracy: 0.001
        )
        XCTAssertEqual(
            progress.todayMovement,
            frozenToday + meters(steps: 6000) * ratio(hours: 2),
            accuracy: 0.001
        )
    }

    /// 中午改强度只影响之后：位置不跳，当日按分段（前 8 小时按旧强度，之后按新强度）。
    func testMidDayIntensityChangeOnlyAffectsAfterwards() throws {
        let context = try makeContext()
        let companion = makeCompanion(dailySteps: 6000)
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        let progress = service.ensureProgress(companion: companion, route: route, context: context, now: today(hour: 6))
        let noon = today(hour: 12)
        service.settle(context: context, companion: companion, route: route, now: noon)
        let beforeChange = meters(steps: 6000) * ratio(hours: 6)
        XCTAssertEqual(progress.totalDistance, beforeChange, accuracy: 0.001)

        // 先按旧目标结算，再写新目标（换模式/改强度都必须走这个顺序）。
        service.prepareForTargetChange(
            context: context,
            companion: companion,
            route: route,
            now: noon
        )
        companion.dailySteps = 12_000
        context.saveAndLog()

        // 换目标的瞬间位置不跳。
        service.settle(context: context, companion: companion, route: route, now: noon)
        XCTAssertEqual(progress.totalDistance, beforeChange, accuracy: 0.001)

        // 之后按新目标推进：12:00 → 14:00 记新强度 2 小时的量。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 14))
        XCTAssertEqual(
            progress.totalDistance,
            beforeChange + meters(steps: 12_000) * ratio(hours: 2),
            accuracy: 0.001
        )
        // 今日量 = 旧段 6 小时 + 新段 2 小时。
        XCTAssertEqual(
            progress.todayMovement,
            meters(steps: 6000) * ratio(hours: 6) + meters(steps: 12_000) * ratio(hours: 2),
            accuracy: 0.001
        )
    }

    /// 换形象只是换"皮"：线路运动数据每条线路只有一份、所有形象共用，
    /// 归属直接改到新形象（不复制、不新建）；旅行日记与超越记录仍留在原形象。
    func testAppearanceSwitchKeepsSingleSharedProgressRecord() throws {
        let context = try makeContext()
        let route = makeRoute(name: "线路")
        context.insert(route)

        let fox = makeCompanion(type: .fox)
        context.insert(fox)
        let state = AppState(installDate: .now, currentCompanion: fox)
        context.insert(state)
        context.saveAndLog()

        // 狐狸在 8:00 切入，12:00 已按旧目标结算：位置与今日量都是自洽的。
        let noon = today(hour: 12)
        let foxProgress = service.ensureProgress(companion: fox, route: route, context: context, now: today(hour: 8))
        service.settle(context: context, companion: fox, route: route, now: noon)
        foxProgress.lastReachedNodeIndex = 2
        foxProgress.lastOvertakeLeader = .userOvertakes
        context.saveAndLog()
        let inheritedPosition = foxProgress.totalDistance
        let inheritedToday = foxProgress.todayMovement
        XCTAssertGreaterThan(inheritedPosition, 0)

        // 换形象（狐狸 → 团团）：模式与强度一致，因此今日段原样继承、数据一动不动。
        let bear = Companion(
            name: CompanionType.bear.displayName,
            type: .bear,
            personality: .energetic,
            mode: .fixed,
            dailySteps: 6000
        )
        let activated = service.activate(
            candidate: bear,
            existingCompanions: [fox],
            appState: state,
            context: context,
            route: route,
            now: noon
        )

        XCTAssertEqual(activated.type, .bear)
        XCTAssertTrue(activated.isActive)
        XCTAssertFalse(fox.isActive)
        XCTAssertEqual(state.currentCompanion?.id, activated.id)

        // 这条线路上仍然只有一条记录，只是归属换成了新形象。
        let allRecords = try context.fetch(FetchDescriptor<CompanionRouteProgress>())
        XCTAssertEqual(allRecords.count, 1)
        XCTAssertEqual(allRecords.first?.route.id, route.id)
        XCTAssertEqual(allRecords.first?.companion.id, activated.id)
        XCTAssertTrue(fox.progresses.isEmpty)

        let bearProgress = service.progress(companion: activated, route: route, context: context)
        XCTAssertEqual(bearProgress?.totalDistance ?? -1, inheritedPosition, accuracy: 0.001)
        XCTAssertEqual(bearProgress?.todayMovement ?? -1, inheritedToday, accuracy: 0.001)
        XCTAssertEqual(bearProgress?.daySegmentStart, today(hour: 8))
        XCTAssertEqual(bearProgress?.lastReachedNodeIndex, 2)
        XCTAssertEqual(bearProgress?.lastOvertakeLeader, .userOvertakes)

        // 日记与超越记录仍归原形象，不迁移。
        XCTAssertTrue(activated.diaries.isEmpty)
        XCTAssertTrue(activated.overtakeEvents.isEmpty)

        // 继承后继续推进：位置从继承值往前，而不是回到起点。
        service.settle(context: context, companion: activated, route: route, now: today(hour: 14))
        XCTAssertGreaterThan(bearProgress?.totalDistance ?? 0, inheritedPosition)

        // 再切回狐狸：同一条线路的数据依然只有一份，位置跟着走，不会回到狐狸的旧进度。
        let newPosition = bearProgress?.totalDistance ?? 0
        let backToFox = service.activate(
            candidate: fox,
            existingCompanions: [fox, activated],
            appState: state,
            context: context,
            route: route,
            now: today(hour: 14)
        )
        XCTAssertEqual(backToFox.type, .fox)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CompanionRouteProgress>()).count, 1)
        let foxRecord = service.progress(companion: backToFox, route: route, context: context)
        XCTAssertEqual(foxRecord?.totalDistance ?? -1, newPosition, accuracy: 0.001)
        XCTAssertTrue(activated.progresses.isEmpty)
    }

    // MARK: - 影子模式

    /// 影子模式读不到昨天的步数记录：目标为 0、当天休息，且标记"未解析"；
    /// 数据到齐后当天重结算一次（按今日段重算取差，位置补上应有的部分）。
    func testShadowModeRestsWithoutYesterdayDataAndResettlesWhenDataArrives() throws {
        let context = try makeContext()
        let companion = makeCompanion(mode: .shadow)
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        let cutIn = today(hour: 8)
        let progress = service.ensureProgress(companion: companion, route: route, context: context, now: cutIn)
        let afternoon = today(hour: 14)

        // 昨天没读到记录：目标 0，伙伴今天休息。
        service.settle(
            context: context,
            companion: companion,
            route: route,
            now: afternoon,
            userStepsForDay: { _ in nil }
        )
        XCTAssertEqual(progress.totalDistance, 0, accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, 0, accuracy: 0.001)
        XCTAssertEqual(progress.todayTargetSteps, 0)
        XCTAssertEqual(progress.todayTargetResolved, false)

        // 数据到齐（昨天的步数补上）：当天重结算，按今天 8:00 起的段补足。
        let yesterday = day(offset: -1, hour: 12)
        service.settle(
            context: context,
            companion: companion,
            route: route,
            now: afternoon,
            userStepsForDay: { day in Calendar.current.isDate(day, inSameDayAs: yesterday) ? 8000 : nil }
        )
        XCTAssertEqual(progress.todayTargetSteps, 8000)
        XCTAssertEqual(progress.todayTargetResolved, true)
        XCTAssertEqual(progress.todayMovement, meters(steps: 8000) * ratio(hours: 6), accuracy: 0.001)
        XCTAssertEqual(progress.totalDistance, meters(steps: 8000) * ratio(hours: 6), accuracy: 0.001)
    }

    /// 影子模式跨天逐日结清：每一天走的是"那一天的前一天"用户步数；缺口天按 0 计（伙伴休息）。
    func testShadowModeBackfillUsesEachDayPreviousSteps() throws {
        let context = try makeContext()
        let companion = makeCompanion(mode: .shadow)
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        // 昨天 12:00 结算过；昨天那一天的目标 = 前天用户走的 10000 步。
        let anchor = day(offset: -1, hour: 12)
        let progress = service.ensureProgress(companion: companion, route: route, context: context, now: anchor)
        service.settle(context: context, companion: companion, route: route, now: anchor)
        XCTAssertEqual(progress.totalDistance, 0, accuracy: 0.001)

        let twoDaysAgo = day(offset: -2, hour: 12)
        let stepsForDay: (Date) -> Int? = { day in
            Calendar.current.isDate(day, inSameDayAs: twoDaysAgo) ? 10_000 : nil
        }

        // 今天 10:00 结算：补齐 [昨天 12:00, 今天 0 点) = 昨天 12:00–22:00（10 小时）；
        // 今天的目标取"昨天的步数"，昨天没读到 → 0，伙伴今天休息。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 10), userStepsForDay: stepsForDay)
        XCTAssertEqual(progress.totalDistance, meters(steps: 10_000) * ratio(hours: 10), accuracy: 0.001)
        XCTAssertEqual(progress.todayTargetSteps, 0)
        XCTAssertEqual(progress.todayTargetResolved, false)
        XCTAssertEqual(progress.todayMovement, 0, accuracy: 0.001)
    }

    /// 影子模式读不到数据时不回退伙伴性格的默认强度（读不到就是不运动）。
    func testShadowTargetDoesNotFallBackToPersonalityDefault() {
        let energetic = makeCompanion(mode: .shadow, type: .fox, personality: .energetic)
        let gentle = makeCompanion(mode: .shadow, type: .bear, personality: .gentle)

        XCTAssertEqual(calculator.todayTargetSteps(for: energetic, userYesterdaySteps: nil), 0)
        XCTAssertEqual(calculator.todayTargetSteps(for: gentle, userYesterdaySteps: nil), 0)
        XCTAssertEqual(calculator.todayTargetSteps(for: energetic, userYesterdaySteps: 0), 0)
        XCTAssertEqual(calculator.todayTargetSteps(for: energetic, userYesterdaySteps: 9000), 9000)
        XCTAssertEqual(calculator.todayTargetSteps(for: makeCompanion(dailySteps: 8888), userYesterdaySteps: nil), 8888)
    }

    func testResumingAfterTwoDaysPreservesPreviouslyEarnedDistance() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "跨天线路")
        context.insert(companion)
        context.insert(route)
        let progress = service.ensureProgress(companion: companion, route: route, context: context,
                                              now: day(offset: -2, hour: 12))
        progress.totalDistance = 5000
        service.settle(context: context, companion: companion, route: route, now: today(hour: 14))
        let backfill = meters(steps: 6000) * (1 + ratio(hours: 10))
        let todayCredited = meters(steps: 6000) * ratio(hours: 8)
        XCTAssertEqual(progress.totalDistance, 5000 + backfill + todayCredited, accuracy: 0.001)
        XCTAssertEqual(progress.todayTargetSteps, 6000)
        XCTAssertEqual(progress.todayTargetResolved, true)
        XCTAssertEqual(progress.daySegmentStart, today(hour: 6))
        XCTAssertEqual(progress.todayMovement, todayCredited, accuracy: 0.001)
    }

    // MARK: - 终点

    func testCrossDaySettlementCannotOvershootFinish() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "短线路", totalDistance: 700)
        context.insert(companion)
        context.insert(route)
        let progress = service.ensureProgress(companion: companion, route: route, context: context,
                                              now: day(offset: -3, hour: 6))
        for offset in [-1, 0] {
            service.settle(context: context, companion: companion, route: route, now: day(offset: offset, hour: 12))
            XCTAssertEqual(progress.totalDistance, 700)
            XCTAssertEqual(progress.totalSteps, 1_000)
            XCTAssertEqual(progress.todayMovement, 0)
        }
    }

    /// 到终点完全停走（位置不再增长、今日量冻结），拉回中途后恢复行走。
    func testReachingRouteEndStopsAndPullBackRestartsToday() throws {
        let context = try makeContext()
        let companion = makeCompanion(dailySteps: 60_000)
        let route = makeRoute(name: "短线路", totalDistance: 40_000)
        context.insert(companion)
        context.insert(route)

        let progress = service.ensureProgress(companion: companion, route: route, context: context, now: today(hour: 6))
        service.settle(context: context, companion: companion, route: route, now: today(hour: 22))
        XCTAssertEqual(progress.totalDistance, 40_000, accuracy: 0.001)
        let frozenToday = progress.todayMovement
        XCTAssertGreaterThanOrEqual(frozenToday, meters(steps: 60_000))

        // 到终点后即使时间继续走，位置与今日量都冻结（今日量不随时间增长）。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 23))
        XCTAssertEqual(progress.totalDistance, 40_000, accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, frozenToday, accuracy: 0.001)

        // 跨天仍要推进 settledAt，并把今日量归零。
        let tomorrowMorning = day(offset: 1, hour: 10)
        service.settle(context: context, companion: companion, route: route, now: tomorrowMorning)
        XCTAssertEqual(progress.totalDistance, 40_000, accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, 0, accuracy: 0.001)

        // 拉回中途：位置 = 设定值，今日量从零重算。
        service.updatePosition(
            context: context,
            companion: companion,
            route: route,
            displayDistance: 5_000,
            now: tomorrowMorning
        )
        XCTAssertEqual(progress.totalDistance, 5_000, accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, 0, accuracy: 0.001)

        service.settle(context: context, companion: companion, route: route, now: day(offset: 1, hour: 11))
        XCTAssertEqual(progress.totalDistance, 5_000 + meters(steps: 60_000) * ratio(hours: 1), accuracy: 0.001)
        XCTAssertEqual(progress.todayMovement, meters(steps: 60_000) * ratio(hours: 1), accuracy: 0.001)
    }

    /// 回归：把伙伴从终点拉回中途，不能把「伙伴今日 · 步数」清零；
    /// 之后仍按同一条速度（目标 ÷ 6:00–22:00 的 16 小时）继续推进，直到当天目标用完。
    func testPullBackFromRouteEndKeepsTodayStepsAndResumesAtSameSpeed() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        // 线路只有 400 米：伙伴上午很早就走到终点，"被线路卡住"时今日目标远没走完。
        let route = makeRoute(name: "短线路", totalDistance: 400)
        context.insert(companion)
        context.insert(route)

        let progress = service.ensureProgress(companion: companion, route: route, context: context, now: today(hour: 6))

        // 08:00：今日量 = 2 小时 = 6000 步的 2/16 = 750 步；位置被线路长度截在终点。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 8))
        let stepsAtEnd = progress.todayMovement
        XCTAssertEqual(stepsAtEnd, meters(steps: 6000) * ratio(hours: 2), accuracy: 0.001)
        XCTAssertEqual(Int((stepsAtEnd / 0.7).rounded()), 750)
        XCTAssertEqual(progress.totalDistance, 400, accuracy: 0.001)

        // 09:00：到终点后即使今日目标（6000）远没走完，也不再向前走——时间继续流逝，今日量不动。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 9))
        XCTAssertEqual(progress.todayMovement, stepsAtEnd, accuracy: 0.001, "到终点后不再行走")
        XCTAssertEqual(progress.totalDistance, 400, accuracy: 0.001)

        // 09:30 拉到 100 米：位置改了，今日步数必须原样保留（曾经会被清零成 0）。
        service.updatePosition(
            context: context,
            companion: companion,
            route: route,
            displayDistance: 100,
            now: today(hour: 9, minute: 30)
        )
        XCTAssertEqual(progress.totalDistance, 100, accuracy: 0.001)
        XCTAssertEqual(
            progress.todayMovement,
            stepsAtEnd,
            accuracy: 0.001,
            "拉回位置不能清零伙伴今日步数"
        )
        XCTAssertEqual(progress.daySegmentStart, today(hour: 9, minute: 30), "停在终点的那段时间不算走路")

        // 10:30：按同一条速度继续 —— 目标 6000 步 ÷ 16 小时 = 375 步/小时。
        service.settle(context: context, companion: companion, route: route, now: today(hour: 10, minute: 30))
        let expected = stepsAtEnd + meters(steps: 6000) * ratio(hours: 1)
        XCTAssertEqual(progress.todayMovement, expected, accuracy: 0.001)
        XCTAssertEqual(Int((expected / 0.7).rounded()), 1125, "750 + 375，速度不变")
        // 位置也随之内推进（拉回后不再冻结）。
        XCTAssertEqual(progress.totalDistance, 100 + meters(steps: 6000) * ratio(hours: 1), accuracy: 0.001)
    }

    // MARK: - 强度解析

    /// 自定义输入解析：忽略千分位与空格，越界收敛到允许区间，非法输入返回 nil 保持原值。
    func testNormalizedIntensityParsesAndClamps() {
        XCTAssertEqual(Companion.normalizedIntensity(from: "8888"), 8888)
        XCTAssertEqual(Companion.normalizedIntensity(from: "8,888"), 8888)
        XCTAssertEqual(Companion.normalizedIntensity(from: " 12 000 "), 12000)
        XCTAssertEqual(
            Companion.normalizedIntensity(from: "100"),
            Companion.intensityRange.lowerBound
        )
        XCTAssertEqual(
            Companion.normalizedIntensity(from: "999999"),
            Companion.intensityRange.upperBound
        )
        XCTAssertNil(Companion.normalizedIntensity(from: "abc"))
        XCTAssertNil(Companion.normalizedIntensity(from: ""))
        XCTAssertNil(Companion.normalizedIntensity(from: "0"))
    }
}
