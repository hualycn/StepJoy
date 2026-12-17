//
//  CompanionProgressService.swift
//  StepJoy
//
//  职责：伙伴进度领域服务（结算 settle / 起步切入 / 启用与换形象 / 位置调整 / 节点到达 /
//       超越检测与日记生成），收敛原先散在 View 层的业务逻辑，View 只做事件转发。
//  依赖：SwiftData、CompanionRouteProgress、CompanionProgressCalculator、OvertakeDetector、
//       DiaryGenerator、NotificationScheduler。
//  被谁使用：RootTabView（经 AppContainer 组装注入）。
//
//  结算口径（settle）：
//  1. 跨天：把 [settledAt, 今天 0 点) 的历史段按逐日 6:00–22:00 窗口结清加进位置，重置今日字段，
//     并且**今天的量从当天固定的 6:00 起算**（不是"今天第一次结算的时刻"）；
//  2. 今日量 = prior + 目标步数 × 0.7 × (daySegmentStart → now 落在 6:00–22:00 的时长比例)；
//  3. delta = 今日量 − todayMovement，位置只加这个差（"重算取差"），因此 settle 天然幂等；
//  4. 到终点（position ≥ 全程）完全停走：位置不再增长、今日量冻结，跨天仍推进 settledAt 并把今日量归零。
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

    /// 查找伙伴在某条线路上的进度记录。
    func progress(companion: Companion, route: Route, context: ModelContext) -> CompanionRouteProgress? {
        let companionID = companion.id
        let routeID = route.id
        let descriptor = FetchDescriptor<CompanionRouteProgress>(
            predicate: #Predicate { $0.companion.id == companionID && $0.route.id == routeID }
        )
        // 谓词不稳定时会自动退化为内存过滤（见 ModelContext.firstMatch）。
        return context.firstMatch(descriptor) {
            $0.companion.id == companionID && $0.route.id == routeID
        }
    }

    /// 确保伙伴在某条线路上有一条独立的进度记录，不存在则新建并立即落库。
    ///
    /// 新建记录以当下为结算锚点、今日段从 max(今天 6:00, now) 起算：
    /// 首次切到（或首次踏上）一条全新线路时伙伴从 0 开始，不会凭空带上当天已经过去的那段时间。
    @discardableResult
    func ensureProgress(
        companion: Companion,
        route: Route,
        context: ModelContext,
        now: Date = .now
    ) -> CompanionRouteProgress {
        if let existing = progress(companion: companion, route: route, context: context) {
            return existing
        }
        let created = CompanionRouteProgress(
            totalSteps: 0,
            totalDistance: 0,
            updatedAt: now,
            todayMovement: 0,
            settledAt: now,
            daySegmentStart: activeSegmentStart(for: now),
            todayMovementPrior: 0,
            todayTargetSteps: nil,
            todayTargetResolved: false,
            companion: companion,
            route: route
        )
        context.insert(created)
        // 立即落库：同一次启动里 settle / 节点检查 / 位置调整会连续调用本方法，
        // 只有落库后才能保证后续查询拿到的是同一条记录，不会插入重复进度。
        context.saveAndLog()
        return created
    }

    /// 伙伴当前在这条线路上的位置（米），委托纯计算器（只读落库值，不投影）。
    func currentDistance(routeProgress: CompanionRouteProgress?, route: Route) -> Double {
        CompanionProgressCalculator().currentDistance(routeProgress: routeProgress, route: route)
    }

    // MARK: - 结算

    /// 结算伙伴在某条线路上的进度（幂等）。
    ///
    /// 同时承担三件事：
    /// 1. 跨天：把 [settledAt, 今天 0 点) 的历史段按逐日活跃窗口结清加进位置，并重置今日字段
    ///    （prior = 0、todayMovement = 0、今日段起点 = **今天 6:00**）；
    /// 2. 解析今日目标：影子模式读不到昨天记录时目标为 0 且保持"未解析"，数据到齐后当天可重结算；
    /// 3. 用"重算取差"推进位置：只把（今日量 − todayMovement）加进位置，所以重复调用不会重复累加。
    ///
    /// - Parameter userStepsForDay: 查某一天用户步数的闭包（影子模式解析/逐日结清用）；
    ///   返回 nil 表示**没读到**数据（区别于读到 0 步）。
    @discardableResult
    func settle(
        context: ModelContext,
        companion: Companion,
        route: Route,
        now: Date = .now,
        userStepsForDay: ((Date) -> Int?)? = nil
    ) -> CompanionRouteProgress {
        let progress = ensureProgress(companion: companion, route: route, context: context, now: now)
        let calculator = CompanionProgressCalculator()
        let calendar = Calendar.current
        let totalDistance = max(route.totalDistance, 0)
        let todayStart = calendar.startOfDay(for: now)
        // 今天的目标段起点固定为活跃窗口起点（6:00）：跨天重置、旧记录迁移都用它。
        // 需要"从当下重新起算"的场景（新记录 / 切入 / 切走回来 / 改目标重定段）另有 activeSegmentStart(for:)。
        let todayWindowStart = windowStart(for: now)

        var position = progress.totalDistance
        var todayMovement = progress.todayMovement ?? 0
        var prior = progress.todayMovementPrior ?? 0
        var segmentStart = progress.daySegmentStart

        // 1. 跨天结清：只补"实际发生"的历史段（[锚点, 今天 0 点)），今天的部分由今日段重算。
        //    旧记录（本字段引入前）没有 settledAt，退回用 updatedAt 当锚点——
        //    旧口径的跨天累加本来就以 updatedAt 为基准，这样迁移后不会凭空漏掉若干天。
        let anchor = progress.settledAt ?? progress.updatedAt
        if anchor < todayStart {
            position += calculator.accruedMetersAcrossDays(
                from: anchor,
                to: todayStart,
                targetStepsForDay: { day in
                    calculator.fullDayTargetSteps(for: companion, day: day, userStepsForDay: userStepsForDay)
                }
            )
            todayMovement = 0
            prior = 0
            // 今天的量必须从当天固定的 6:00 起算，而不是"今天第一次结算的时刻"。
            // 用后者会把 [今天 6:00, 首次结算) 这段时间白扔：例如当天第一次打开 App 是 07:20，
            // 08:10 时只按 50 分钟结算（目标 6000 显示约 310 步），而正确值是 130 分钟（约 813 步）。
            // 代价（已确认接受）：如果一整天没打开 App、晚上才打开，会在打开这一刻把
            // [今天 6:00, now] 的量一次性补上，位置跳一段——与"跨天补历史几天"同一取舍。
            segmentStart = todayWindowStart
        }

        // 旧记录（今日段字段引入前）没有记录段起点：与跨天同口径，今天从 6:00 起算。
        if segmentStart == nil {
            segmentStart = todayWindowStart
            prior = 0
            todayMovement = 0
        }
        let resolvedSegmentStart = segmentStart ?? todayWindowStart

        // 2. 解析今日目标：影子模式取"用户昨天的步数"，读不到记录时目标 0（当天休息）且标记未解析。
        let shadowSource = calendar.date(byAdding: .day, value: -1, to: todayStart)
        let yesterdaySteps = shadowSource.flatMap { userStepsForDay?($0) }
        let targetSteps = calculator.todayTargetSteps(for: companion, userYesterdaySteps: yesterdaySteps)
        let targetResolved = companion.mode == .fixed || yesterdaySteps != nil

        // 3. 今日量 = prior + 目标 × 0.7 × 今日段活跃窗口比例（数据到齐后重算也不会重复累加）。
        let todayAmount = prior + calculator.accruedMeters(
            targetSteps: targetSteps,
            from: resolvedSegmentStart,
            to: now
        )

        // 4. 推进位置：到终点（position ≥ 全程）完全停走——位置不增长、今日量冻结。
        if totalDistance > 0, position >= totalDistance {
            // 到终点：什么都不加（跨天时上面已把今日量归零）。
        } else {
            position = min(max(position + (todayAmount - todayMovement), 0), totalDistance)
            todayMovement = todayAmount
        }

        progress.totalDistance = position
        progress.totalSteps = steps(for: position)
        progress.todayMovement = todayMovement
        progress.todayMovementPrior = prior
        progress.daySegmentStart = resolvedSegmentStart
        progress.todayTargetSteps = targetSteps
        progress.todayTargetResolved = targetResolved
        progress.settledAt = now
        progress.updatedAt = now
        context.saveAndLog()
        return progress
    }

    /// 目标/模式变更后的"重定今日段"：先按旧目标结算，再把已计入的今日量沉淀为 prior，
    /// 新目标只影响之后的时段（当日按分段推进，位置不跳）。
    ///
    /// 调用顺序：`prepareForTargetChange` → 写入新目标 → 下次 settle 自动按新目标解析。
    /// - Returns: 该线路的进度记录（settle 之后的同一条记录）。
    @discardableResult
    func prepareForTargetChange(
        context: ModelContext,
        companion: Companion,
        route: Route,
        now: Date = .now,
        userStepsForDay: ((Date) -> Int?)? = nil
    ) -> CompanionRouteProgress {
        let progress = settle(
            context: context,
            companion: companion,
            route: route,
            now: now,
            userStepsForDay: userStepsForDay
        )
        reanchorTodaySegment(context: context, companion: companion, route: route, now: now)
        return progress
    }

    /// 把今日段重定到当下：已计入的今日量沉淀为 prior，今日目标标记为待重新解析。
    ///
    /// 这是"改目标只影响之后"的关键一步——不重定段的话，新目标会按整段重算，
    /// 表现为"中午改了强度、位置立刻跳一下"。
    func reanchorTodaySegment(
        context: ModelContext,
        companion: Companion,
        route: Route,
        now: Date = .now
    ) {
        let progress = ensureProgress(companion: companion, route: route, context: context, now: now)
        progress.todayMovementPrior = progress.todayMovement ?? 0
        progress.daySegmentStart = activeSegmentStart(for: now)
        progress.todayTargetResolved = false
        progress.settledAt = now
        progress.updatedAt = now
        context.saveAndLog()
    }

    // MARK: - 启用 / 起步

    /// 启用（或更换）伙伴。
    ///
    /// - 同一个伙伴改模式/强度：先按旧目标结算，再把今日段重定到当下（只影响之后）；
    /// - 换形象（类型不同）：只是换"皮"（页面展现与伙伴话术）。伙伴的运动数据每条线路只有一份，
    ///   所有形象共用，因此这里先把旧形象结算到当下，再把**记录归属**改到新形象即可——
    ///   不复制、不新建，也不会出现同一条线路两份数据；
    ///   旅行日记与超越记录仍留在原形象，不迁移；
    /// - 全局只有一个激活伙伴（Companion.isActive），并把激活项写回全局状态。
    /// - Returns: 最终生效的伙伴实例。
    @discardableResult
    func activate(
        candidate: Companion,
        existingCompanions: [Companion],
        appState: AppState?,
        context: ModelContext,
        route: Route? = nil,
        userStepsForDay: ((Date) -> Int?)? = nil,
        now: Date = .now
    ) -> Companion {
        let previous = appState?.currentCompanion ?? existingCompanions.first { $0.isActive }
        let existing = existingCompanions.first { $0.type == candidate.type }
        let target = existing ?? candidate
        let isAppearanceSwitch = previous.map { $0.id != target.id } ?? false
        // 目标（模式/强度）真的变了才需要重定今日段；没变时保持原有分段，今日数据一动不动。
        let didChangeTarget = previous == nil
            || previous?.mode != candidate.mode
            || previous?.dailySteps != candidate.dailySteps

        // 换目标/换模式/换形象都必须"先按旧目标 settle"：已经走过的部分不重算、不跳变。
        if let route, let previous, previous.id == target.id {
            // 同一个伙伴改配置：先按旧目标结算，再重定今日段，随后才写入新目标。
            prepareForTargetChange(
                context: context,
                companion: target,
                route: route,
                now: now,
                userStepsForDay: userStepsForDay
            )
        } else if let route, let previous, isAppearanceSwitch {
            settle(context: context, companion: previous, route: route, now: now, userStepsForDay: userStepsForDay)
        }

        if existing == nil {
            context.insert(candidate)
        }
        if let previous, isAppearanceSwitch {
            transferProgressRecords(from: previous, to: target, context: context)
            // 归属变更先落库：后面的 settle / ensureProgress 才能稳定查到这条记录。
            context.saveAndLog()
        }

        target.personality = candidate.personality
        target.mode = candidate.mode
        target.dailySteps = candidate.dailySteps

        // 新目标的节奏从当下开始：已计入的今日量沉淀为 prior，位置与今日数据都不跳。
        if let route {
            if didChangeTarget {
                // 1) 重定今日段：已计入的部分沉淀为 prior，新目标只影响之后；
                // 2) 立刻按新目标结算一次：让落库的今日目标马上就是新值。
                //    少了第 2 步的话，界面会一直读到上一位伙伴/上一次配置的旧目标，
                //    看起来像"换了伙伴但目标没变"，要等下一次同步才纠正。
                reanchorTodaySegment(context: context, companion: target, route: route, now: now)
                settle(
                    context: context,
                    companion: target,
                    route: route,
                    now: now,
                    userStepsForDay: userStepsForDay
                )
            } else {
                // 目标没变：只保证这条线路上有记录，位置与今日段保持原样（不重新起算）。
                ensureProgress(companion: target, route: route, context: context, now: now)
            }
        }

        for companion in existingCompanions where companion.id != target.id {
            companion.isActive = false
        }
        target.isActive = true
        appState?.currentCompanion = target
        context.saveAndLog()
        return target
    }

    /// 换形象：把"线路运动数据"的归属从旧形象改到新形象（同一条线路始终只有一份记录）。
    ///
    /// 换形象不改运动数据本身：位置、今日实际运动、今日目标段、节点与超越基准都原样保留，
    /// 只是换了个形象在读它。若新形象此前留下过这条线路的旧记录，则以当前正在用的这份为准，
    /// 删掉那条过期的，保证"每条线路一条数据"。
    private func transferProgressRecords(
        from source: Companion,
        to target: Companion,
        context: ModelContext
    ) {
        // 先快照：循环里会把记录的归属改走，不能一边遍历关系数组一边改它。
        let records = source.progresses
        for record in records {
            let route = record.route
            // 新形象此前用过这条线路时留下的旧记录：已被当前这份取代，直接删掉。
            if let stale = progress(companion: target, route: route, context: context) {
                context.delete(stale)
            }
            record.companion = target
        }
    }

    /// 伙伴在（新的）线路上起步：确保 (伙伴, 线路) 有独立进度记录，并把结算锚点推到当下。
    ///
    /// 切入即起算：切走期间这条线路冻结（不做跨天补齐），切入后今日量只从切入时刻起算；
    /// 已经计入的今日量沉淀为 prior，因而不会被重复计入，也不会丢失。
    func start(companion: Companion?, route: Route?, context: ModelContext, now: Date = .now) {
        guard let companion, let route else { return }
        let progress = ensureProgress(companion: companion, route: route, context: context, now: now)
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)

        if let settledAt = progress.settledAt, calendar.startOfDay(for: settledAt) < todayStart {
            // 跨天切入：今天重新开始，昨天的今日量归零。
            progress.todayMovement = 0
            progress.todayMovementPrior = 0
        }
        progress.todayMovementPrior = progress.todayMovement ?? 0
        progress.daySegmentStart = activeSegmentStart(for: now)
        progress.todayTargetResolved = false
        progress.settledAt = now
        progress.updatedAt = now
        context.saveAndLog()
    }

    // MARK: - 位置调整

    /// 手动调整伙伴在线路上的位置（CompanionPositionSheet 确认回调）。
    ///
    /// 口径：先结算（把该结算的运动量落进位置），再**只写 position**——今日数据保持不变。
    /// 从终点拉回中途时同样不清零今日量：只把今日段起点重定到当下（停在终点的那段不算走路），
    /// 已经计入的今日量沉淀为 prior，之后按同一条速度继续推进，直到当天目标用完。
    /// 手动调整不产生任何事件：超越基准置 nil 静默重建；节点基准单调不回退（不补发也不撤销日记）。
    /// - Parameter displayDistance: 界面上看到的伙伴位置（米）。
    func updatePosition(
        context: ModelContext,
        companion: Companion,
        route: Route,
        displayDistance: Double,
        now: Date = .now,
        userStepsForDay: ((Date) -> Int?)? = nil
    ) {
        let progress = settle(
            context: context,
            companion: companion,
            route: route,
            now: now,
            userStepsForDay: userStepsForDay
        )

        let wasAtEnd = route.totalDistance > 0 && progress.totalDistance >= route.totalDistance
        let clamped = min(max(displayDistance, 0), max(route.totalDistance, 0))
        progress.totalDistance = clamped
        progress.totalSteps = steps(for: clamped)

        if wasAtEnd, clamped < route.totalDistance {
            // 从终点拉回中途：伙伴恢复行走，但"已经走过的今日量"不清零——
            // 清零会让伙伴页的「伙伴今日 · 步数」凭空归 0（用户看到的是"刚拉回来步数就没了"）。
            // 只把今日段起点重定到当下：停在终点的那段时间不算走路，
            // 之后从当前进度按同一条速度（目标 ÷ 6:00–22:00）继续推进。
            progress.todayMovementPrior = progress.todayMovement ?? 0
            progress.daySegmentStart = activeSegmentStart(for: now)
        }

        // 手动调整位置不产生任何事件：超越基准静默重建，节点基准单调不回退。
        progress.lastOvertakeLeaderRaw = nil
        let segments = route.segments.sorted { $0.order < $1.order }
        if !segments.isEmpty {
            let index = ProgressCalculator().calculate(
                distance: clamped,
                nodeDistances: segments.map(\.distanceFromStart)
            ).prevIndex ?? 0
            progress.lastReachedNodeIndex = max(progress.lastReachedNodeIndex ?? 0, index)
        }

        progress.settledAt = now
        progress.updatedAt = now
        context.saveAndLog()
    }

    // MARK: - 节点到达

    /// 伙伴跨过新节点（或抵达终点）时生成日记并发送提醒。
    /// - Parameter companionDistance: 伙伴当前位置（米，已结算）。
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
    ///
    /// 基准说明：上一次的领先者持久化在 `CompanionRouteProgress.lastOvertakeLeader` 上，
    /// 不再依赖"超越事件表里最新一条"——那样首次判定永远建立不了基准，超越功能会整体失效。
    /// 首次判定（还没有基准，如刚手动调整过位置/重置过线路）只把当前领先者写成基准、不产生事件。
    @discardableResult
    func detectOvertakeAndGenerateDiary(
        context: ModelContext,
        companion: Companion,
        route: Route,
        userDistance: Double,
        companionDistance: Double
    ) -> OvertakeEvent? {
        let progress = ensureProgress(companion: companion, route: route, context: context)
        let result = overtakeDetector.detect(
            userDistance: userDistance,
            companionDistance: companionDistance,
            lastKnownLeader: progress.lastOvertakeLeader
        )

        // 差距在防抖阈值内时 type 为 nil：连基准都不建立（还没分出谁在前）。
        guard let currentLeader = result.type else { return nil }

        // 还没有基准：写入基准后返回，不产生事件。
        if progress.lastOvertakeLeader == nil {
            progress.lastOvertakeLeader = currentLeader
            context.saveAndLog()
            return nil
        }

        guard result.isNewOvertake else { return nil }

        // 领先者翻转 → 记事件，并把基准更新成新的领先者。
        progress.lastOvertakeLeader = currentLeader
        let type = currentLeader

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

    // MARK: - 内部工具

    /// 今日目标段的起点：今天活跃窗口起点（6:00）与给定时刻的较晚者。
    private func activeSegmentStart(for date: Date) -> Date {
        max(windowStart(for: date), date)
    }

    /// 今天活跃窗口的固定起点（6:00），不随结算时刻变化。
    ///
    /// 跨天重置与"旧记录迁移"用它：伙伴在 6:00–22:00 内按时间匀速推进，
    /// 所以今天的量应当从 6:00 起算，而不是从"今天第一次打开 App 的时刻"起算。
    private func windowStart(for date: Date) -> Date {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: date)
        return calendar.date(
            byAdding: .hour,
            value: CompanionProgressCalculator.activeStartHour,
            to: todayStart
        ) ?? todayStart
    }

    /// 位置对应的累计步数（按每步 0.7 米估算，仅作记录展示用）。
    private func steps(for distance: Double) -> Int {
        Int((distance / CompanionProgressCalculator.metersPerStep).rounded())
    }
}
