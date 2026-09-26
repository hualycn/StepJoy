//
//  CompanionProgressTests.swift
//  StepJoyTests
//
//  职责：验证伙伴进度按线路隔离：全新线路从 0 开始，今日渐进从该线路的起步时刻起算，
//       手动调整位置后显示值即设定值；自定义强度按用户输入步数推进。
//  依赖：Companion（强度预设/区间）、CompanionProgressCalculator、CompanionProgressService、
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

    // MARK: - 测试脚手架

    private func makeContext() throws -> ModelContext {
        let schema = Schema([
            RouteNode.self,
            Route.self,
            RouteSegment.self,
            RouteProgress.self,
            Companion.self,
            CompanionRouteProgress.self,
            OvertakeEvent.self,
            CompanionDiary.self,
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        return container.mainContext
    }

    private func makeCompanion(dailySteps: Int = 6000) -> Companion {
        Companion(
            name: "阿步",
            type: .fox,
            personality: .energetic,
            mode: .fixed,
            dailySteps: dailySteps
        )
    }

    private func makeRoute(name: String, totalDistance: Double = 48_000) -> Route {
        Route(name: name, totalDistance: totalDistance)
    }

    /// 今天的某个时刻（本地时区）。
    private func today(hour: Int, minute: Int = 0) -> Date {
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: .now)
        return calendar.date(byAdding: DateComponents(hour: hour, minute: minute), to: dayStart) ?? dayStart
    }

    /// 每日目标对应的整日距离（米）。
    private func fullDayDistance(steps: Int = 6000) -> Double {
        Double(steps) * CompanionProgressCalculator.metersPerStep
    }

    // MARK: - 全新线路从 0 开始

    /// 刚切换到一条全新线路时，伙伴距离必须是 0，而不是凭空带上当天已经过去的时间。
    func testFreshRouteStartsFromZero() {
        let companion = makeCompanion()
        let route = makeRoute(name: "全新线路")
        let startedAt = today(hour: 18)
        let progress = CompanionRouteProgress(
            totalSteps: 0,
            totalDistance: 0,
            startedAt: startedAt,
            companion: companion,
            route: route
        )

        XCTAssertEqual(
            calculator.currentDistance(for: companion, routeProgress: progress, route: route, at: startedAt),
            0,
            accuracy: 0.001
        )

        // 之后这条线路上的伙伴从起步时刻接着往前走：18:00-20:00 记 2/16 天的量。
        XCTAssertEqual(
            calculator.currentDistance(for: companion, routeProgress: progress, route: route, at: today(hour: 20)),
            fullDayDistance() * 2 / 16,
            accuracy: 0.001
        )
    }

    /// 该线路上还没有伙伴的进度记录（尚未起步）时，距离为 0。
    func testRouteWithoutCompanionProgressIsZero() {
        let companion = makeCompanion()
        let route = makeRoute(name: "新线路")

        XCTAssertEqual(
            calculator.currentDistance(for: companion, routeProgress: nil, route: route, at: today(hour: 20)),
            0,
            accuracy: 0.001
        )
    }

    /// 每条线路的累计距离互相独立：A 线路的进度不会带去 B 线路。
    func testDistanceIsIndependentPerRoute() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let routeA = makeRoute(name: "线路A")
        let routeB = makeRoute(name: "线路B")
        context.insert(companion)
        context.insert(routeA)
        context.insert(routeB)

        // 线路 A 上伙伴已有 20km 历史累计（旧记录：startedAt 为 nil，按当天 6:00 起算今日渐进）。
        let progressA = CompanionRouteProgress(
            totalSteps: 0,
            totalDistance: 20_000,
            updatedAt: .now,
            startedAt: nil,
            companion: companion,
            route: routeA
        )
        context.insert(progressA)

        // 线路 B 是全新线路：切换时刻建立属于它自己的进度记录。
        let progressB = service.ensureProgress(companion: companion, route: routeB, context: context)

        XCTAssertEqual(progressB.totalDistance, 0, accuracy: 0.001)
        XCTAssertEqual(
            service.currentDistance(for: companion, routeProgress: progressB, route: routeB),
            0,
            accuracy: 1
        )
        XCTAssertGreaterThanOrEqual(
            service.currentDistance(for: companion, routeProgress: progressA, route: routeA),
            20_000
        )
    }

    /// 本字段引入前的旧记录（startedAt 为 nil）保持原口径：今日渐进从当天 6:00 起算。
    func testLegacyRecordKeepsActiveWindowStart() {
        let companion = makeCompanion()
        let route = makeRoute(name: "老线路")
        let progress = CompanionRouteProgress(
            totalSteps: 0,
            totalDistance: 0,
            startedAt: nil,
            companion: companion,
            route: route
        )

        XCTAssertEqual(
            calculator.currentDistance(for: companion, routeProgress: progress, route: route, at: today(hour: 6)),
            0,
            accuracy: 0.001
        )
        XCTAssertEqual(
            calculator.currentDistance(for: companion, routeProgress: progress, route: route, at: today(hour: 12)),
            fullDayDistance() / 2,
            accuracy: 0.001
        )
        // 非活跃时段（22:00 后）不再推进，封顶为整整一天的量。
        XCTAssertEqual(
            calculator.currentDistance(for: companion, routeProgress: progress, route: route, at: today(hour: 23)),
            fullDayDistance(),
            accuracy: 0.001
        )
    }

    // MARK: - 手动调整位置

    /// 手动调整位置后，界面显示值即用户设定值（把伙伴放回起点就是 0）。
    func testUpdatePositionMatchesSetting() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        // 起点设在今天 6:00：今天的渐进量已累计了一段时间。
        let progress = service.ensureProgress(companion: companion, route: route, context: context)
        progress.startedAt = today(hour: 6)
        context.saveAndLog()

        service.updatePosition(context: context, companion: companion, route: route, displayDistance: 12_000)
        XCTAssertEqual(progress.totalDistance, 12_000, accuracy: 0.001)
        XCTAssertEqual(
            service.currentDistance(for: companion, routeProgress: progress, route: route),
            12_000,
            accuracy: 1
        )

        service.updatePosition(context: context, companion: companion, route: route, displayDistance: 0)
        XCTAssertEqual(progress.totalDistance, 0, accuracy: 0.001)
        XCTAssertEqual(
            service.currentDistance(for: companion, routeProgress: progress, route: route),
            0,
            accuracy: 1
        )
    }

    // MARK: - 跨天累加

    /// 跨天时按整天补齐该线路自己的历史累计，今日渐进回到当天 6:00 起算。
    func testRolloverAccumulatesOwnRoute() throws {
        let context = try makeContext()
        let companion = makeCompanion()
        let route = makeRoute(name: "线路")
        context.insert(companion)
        context.insert(route)

        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
        let progress = CompanionRouteProgress(
            totalSteps: 0,
            totalDistance: 0,
            updatedAt: yesterday,
            startedAt: yesterday,
            companion: companion,
            route: route
        )
        context.insert(progress)

        service.rolloverProgressIfNeeded(context: context, companion: companion, route: route)
        XCTAssertEqual(progress.totalDistance, fullDayDistance(), accuracy: 0.001)

        XCTAssertEqual(
            calculator.currentDistance(for: companion, routeProgress: progress, route: route, at: today(hour: 8)),
            fullDayDistance() + fullDayDistance() * 2 / 16,
            accuracy: 0.001
        )
    }

    // MARK: - 自定义强度

    /// 自定义强度（预设档位之外的步数）同样按"每天一个固定量"推进：整日量 = 步数 × 每步米数。
    func testCustomIntensityDrivesFullDayProgress() {
        let companion = makeCompanion(dailySteps: 8888)
        let route = makeRoute(name: "自定义强度线路")
        let progress = CompanionRouteProgress(
            totalSteps: 0,
            totalDistance: 0,
            startedAt: today(hour: 6),
            companion: companion,
            route: route
        )

        XCTAssertFalse(Companion.isCustomIntensity(6000))
        XCTAssertTrue(Companion.isCustomIntensity(8888))
        XCTAssertEqual(calculator.todayTargetSteps(for: companion), 8888)
        XCTAssertEqual(
            calculator.currentDistance(for: companion, routeProgress: progress, route: route, at: today(hour: 14)),
            fullDayDistance(steps: 8888) / 2,
            accuracy: 0.001
        )
        XCTAssertEqual(
            calculator.currentDistance(for: companion, routeProgress: progress, route: route, at: today(hour: 22)),
            fullDayDistance(steps: 8888),
            accuracy: 0.001
        )
    }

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
