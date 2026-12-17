//
//  DiaryGenerator.swift
//  StepJoy
//
//  职责：旅行日记自动生成器（仅事件触发：到达节点 / 超越 / 完成线路，不做每日例行）。
//  依赖：CompanionDiary、Companion、Route。
//  被谁使用：ViewModel、事件检测逻辑。
//

import Foundation
import SwiftData

/// 日记生成触发器。
enum DiaryTrigger {
    case reachNode(nodeName: String)
    case userOvertakes
    case companionOvertakes
    case finishRoute
    case milestone(distance: Double)
}

/// 旅行日记生成器。
struct DiaryGenerator {

    /// 根据触发事件生成日记内容并写入 SwiftData。
    /// - Parameters:
    ///   - trigger: 触发事件
    ///   - companion: 伙伴
    ///   - route: 线路
    ///   - context: SwiftData 上下文
    /// - Returns: 生成的日记（若已存在同类日记则不重复生成）
    @discardableResult
    func generate(
        for trigger: DiaryTrigger,
        companion: Companion,
        route: Route,
        context: ModelContext
    ) -> CompanionDiary? {
        let content = diaryContent(for: trigger, companion: companion, route: route)
        let type: DiaryType = {
            switch trigger {
            case .reachNode, .milestone:
                return .milestone
            case .finishRoute:
                // 完成线路单独成类：否则会被同一天更早的"到达节点"日记按类型去重挡掉。
                return .routeFinish
            case .userOvertakes, .companionOvertakes:
                return .auto
            }
        }()

        // 防重复：同一天、同一条线路、同一类型只生成一条。
        // 必须带上线路：否则在 A 线路生成的日记会挡住当天 B 线路的同类日记
        //（用户切线路后到达节点，却看不到任何记录）。
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let routeID = route.id
        let existing = companion.diaries.filter {
            calendar.isDate($0.date, inSameDayAs: today)
                && $0.type == type
                && $0.route.id == routeID
        }
        guard existing.isEmpty else { return nil }

        let diary = CompanionDiary(
            date: .now,
            type: type,
            content: content,
            companion: companion,
            route: route
        )
        context.insert(diary)
        context.saveAndLog()
        return diary
    }

    /// 根据触发事件和伙伴性格生成日记文案。
    private func diaryContent(for trigger: DiaryTrigger, companion: Companion, route: Route) -> String {
        let isEnergetic = companion.personality == .energetic

        switch trigger {
        case .reachNode(let nodeName):
            return isEnergetic
                ? "今天走到了\(nodeName)！这里的风景真不错，你也快来看看吧～"
                : "到达\(nodeName)了，在这里休息一下，看看周围的风景。"

        case .userOvertakes:
            return isEnergetic
                ? "你今天走得好快！一下子就超过我了，我要加油追上你！"
                : "你超过我了，走得真稳。我会慢慢跟上的。"

        case .companionOvertakes:
            return isEnergetic
                ? "嘿嘿，我超过你啦！不过别灰心，我们一起加油！"
                : "我先走了一段，你慢慢来，我在前面等你。"

        case .finishRoute:
            return isEnergetic
                ? "我们一起走完了\(route.name)！太棒了！这趟旅行真开心！"
                : "终于走完了\(route.name)，这一路的风景都很美好，辛苦了。"

        case .milestone(let distance):
            let km = Int(distance / 1000)
            return isEnergetic
                ? "已经走了\(km)公里啦！好有成就感，继续前进！"
                : "走了\(km)公里了，进度不错，继续保持。"
        }
    }
}
