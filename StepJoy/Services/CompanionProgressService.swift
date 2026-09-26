//
//  CompanionProgressService.swift
//  StepJoy
//
//  职责：伙伴进度领域服务（进度查询 / 跨天累加 / 位置调整 / 节点到达 / 超越检测与日记生成），
//       收敛原 RootTabView 的业务逻辑，View 层只做事件转发。
//  依赖：SwiftData、CompanionRouteProgress、OvertakeDetector、DiaryGenerator、NotificationScheduler。
//  被谁使用：RootTabView（经 AppContainer 组装注入）。
//

import Foundation
import SwiftData

struct CompanionProgressService {

    private let overtakeDetector: OvertakeDetector
    private let diaryGenerator: DiaryGenerator

    init(
        overtakeDetector: OvertakeDetector = OvertakeDetector(),
        diaryGenerator: DiaryGenerator = DiaryGenerator()
    ) {
        self.overtakeDetector = overtakeDetector
        self.diaryGenerator = diaryGenerator
    }

    // MARK: - 查询

    /// 查找伙伴在某条线路上的历史累计进度。
    func progress(companion: Companion, route: Route, context: ModelContext) -> CompanionRouteProgress? {
        let companionID = companion.id
        let routeID = route.id
        let descriptor = FetchDescriptor<CompanionRouteProgress>(
            predicate: #Predicate { $0.companion.id == companionID && $0.route.id == routeID }
        )
        if let matched = try? context.fetch(descriptor).first {
            return matched
        }
        // 兜底：关系键路径谓词在个别系统版本上可能不稳定，退化为内存过滤（进度记录量级很小）。
        return (try? context.fetch(FetchDescriptor<CompanionRouteProgress>()))?
            .first { $0.companion.id == companionID && $0.route.id == routeID }
    }

    /// 确保伙伴在某条线路上有一条独立的进度记录，不存在则新建并立即落库。
    ///
    /// 新建记录的 `startedAt` 为调用时刻，即这条线路的今日渐进从此刻起算——
    /// 首次切到（或首次踏上）一条全新线路时伙伴从 0 开始，不会带上当天已经过去的时间。
    @discardableResult
    func ensureProgress(
        companion: Companion,
        route: Route,
        context: ModelContext
    ) -> CompanionRouteProgress {
        if let existing = progress(companion: companion, route: route, context: context) {
            return existing
        }
        let created = CompanionRouteProgress(
            totalSteps: 0,
            totalDistance: 0,
            startedAt: .now,
            companion: companion,
            route: route
        )
        context.insert(created)
        // 立即落库：同一次启动里 rollover / 节点检查 / 位置调整会连续调用本方法，
        // 只有落库后才能保证后续查询拿到的是同一条记录，不会插入重复进度。
        context.saveAndLog()
        return created
    }

    /// 伙伴当前累计距离（历史累计 + 今日渐进），委托纯计算器。
    func currentDistance(
        for companion: Companion,
        routeProgress: CompanionRouteProgress?,
        route: Route,
        userYesterdaySteps: Int? = nil
    ) -> Double {
        CompanionProgressCalculator().currentDistance(
            for: companion,
            routeProgress: routeProgress,
            route: route,
            userYesterdaySteps: userYesterdaySteps
        )
    }

    // MARK: - 跨天累加

    /// 伙伴进度跨天累加：上次更新不是今天时，把缺失天数的完整进度累加进历史累计，
    /// 并初始化进度记录（如不存在）。
    ///
    /// 口径说明：伙伴按「固定节奏/影子步数」每天走满自己的目标，因此跨天时按整日补齐历史累计。
    /// 这与展示口径自洽——`currentDistance` 在当天按活跃时段（6:00–22:00）比例渐进，
    /// 到 22:00 已显示为整整一天的量，次日跨天补齐整天不会产生跳变。
    /// 手动调整位置（updatePosition）会把 updatedAt 重置为当下，跨天以新的基准继续累加。
    /// `startedAt` 只在该线路尚未有记录时（或手动调整位置时）重置：跨天后它已早于当天，
    /// 今日渐进自然回到当天 6:00 起算，多条线路各自独立累加、互不影响。
    func rolloverProgressIfNeeded(context: ModelContext, companion: Companion, route: Route) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        let progress = ensureProgress(companion: companion, route: route, context: context)

        let lastUpdateDay = calendar.startOfDay(for: progress.updatedAt)
        guard lastUpdateDay < today else { return }

        // 计算跨天天数，累加每天的完整进度
        let daysBetween = calendar.dateComponents([.day], from: lastUpdateDay, to: today).day ?? 0
        guard daysBetween > 0 else { return }

        let dailyDistance = Double(companion.dailySteps) * CompanionProgressCalculator.metersPerStep
        progress.totalDistance += Double(daysBetween) * dailyDistance
        progress.totalSteps += daysBetween * companion.dailySteps
        progress.updatedAt = Date()
        context.saveAndLog()
    }

    // MARK: - 位置调整

    /// 手动调整伙伴在线路上的位置（CompanionPositionSheet 确认回调）。
    ///
    /// 设定值直接写为该线路的历史累计，并把今日渐进的起点（`startedAt`）重置为当下：
    /// 显示值 = 历史累计 + 今日渐进，重置起点后今日渐进归零，
    /// 因此「确认后界面显示值 == 用户设定值」——把伙伴放回起点就是 0，
    /// 之后它再从设定位置继续往前推进。
    /// - Parameter displayDistance: 界面上看到的伙伴位置（历史累计 + 今日渐进）。
    func updatePosition(
        context: ModelContext,
        companion: Companion,
        route: Route,
        displayDistance: Double
    ) {
        let progress = ensureProgress(companion: companion, route: route, context: context)

        let baseDistance = min(max(displayDistance, 0), route.totalDistance)
        progress.totalDistance = baseDistance
        progress.totalSteps = Int((baseDistance / CompanionProgressCalculator.metersPerStep).rounded())
        progress.startedAt = .now
        progress.updatedAt = .now
        context.saveAndLog()
    }

    // MARK: - 节点到达

    /// 伙伴跨过新节点（或抵达终点）时生成日记并发送提醒。
    /// - Parameter companionDistance: 伙伴当前显示距离（历史累计 + 今日渐进）。
    /// - Returns: 本次新到达的节点；没有新节点时返回 nil。
    ///
    /// 说明：首次检查时只建立基准（`lastReachedNodeIndex`），不补发历史提醒；
    /// 伙伴一次跨越多个节点（如手动设置位置）时只记录最靠前的那个节点。
    @discardableResult
    func checkNodeProgress(
        context: ModelContext,
        companion: Companion,
        route: Route,
        companionDistance: Double
    ) -> RouteNode? {
        let segments = route.segments.sorted { $0.order < $1.order }
        guard !segments.isEmpty else { return nil }

        let currentIndex = ProgressCalculator().calculate(
            distance: companionDistance,
            nodeDistances: segments.map(\.distanceFromStart)
        ).prevIndex ?? 0

        let progress = ensureProgress(companion: companion, route: route, context: context)

        // 首次检查：以当前位置为基准，不回溯补发提醒。
        guard let lastIndex = progress.lastReachedNodeIndex else {
            progress.lastReachedNodeIndex = currentIndex
            context.saveAndLog()
            return nil
        }
        guard currentIndex > lastIndex, segments.indices.contains(currentIndex) else { return nil }

        progress.lastReachedNodeIndex = currentIndex
        context.saveAndLog()

        let node = segments[currentIndex].node
        if currentIndex == segments.count - 1 {
            diaryGenerator.generate(for: .finishRoute, companion: companion, route: route, context: context)
            NotificationScheduler.shared.sendInstantNotification(
                type: .routeFinish,
                body: "\(companion.name) 陪你走完了\(route.name)！"
            )
        } else {
            diaryGenerator.generate(for: .reachNode(nodeName: node.name), companion: companion, route: route, context: context)
            NotificationScheduler.shared.sendInstantNotification(
                type: .companionReachNode,
                body: "\(companion.name) 到达了\(node.name)"
            )
        }
        return node
    }

    // MARK: - 超越检测

    /// 检测超越事件并生成日记；发生新超越时返回新建的事件记录（否则返回 nil）。
    /// - Parameters:
    ///   - routeOvertakeEvents: 当前线路的既有超越事件（由调用方以 @Query 响应式传入）
    @discardableResult
    func detectOvertakeAndGenerateDiary(
        context: ModelContext,
        companion: Companion,
        route: Route,
        userDistance: Double,
        companionDistance: Double,
        routeOvertakeEvents: [OvertakeEvent]
    ) -> OvertakeEvent? {
        let lastLeader = overtakeDetector.lastLeader(from: routeOvertakeEvents)
        let result = overtakeDetector.detect(
            userDistance: userDistance,
            companionDistance: companionDistance,
            lastKnownLeader: lastLeader
        )

        guard result.isNewOvertake, let type = result.type else { return nil }

        // 创建超越事件记录
        let event = OvertakeEvent(
            type: type,
            userDistance: result.userDistance,
            companionDistance: result.companionDistance,
            companion: companion,
            route: route
        )
        context.insert(event)
        context.saveAndLog()

        // 生成超越日记
        diaryGenerator.generate(
            for: type == .userOvertakes ? .userOvertakes : .companionOvertakes,
            companion: companion,
            route: route,
            context: context
        )

        // 发送被超越通知（内部按用户开关过滤）
        if type == .companionOvertakes {
            NotificationScheduler.shared.sendInstantNotification(
                type: .companionOvertakes,
                body: "\(companion.name) 超过你了！快追上去！"
            )
        }

        return event
    }
}
