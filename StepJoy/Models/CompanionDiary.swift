//
//  CompanionDiary.swift
//  StepJoy
//
//  职责：伙伴旅行日记（事件触发时自动生成，伙伴第一人称记录）。
//  依赖：SwiftData、Companion、Route。
//  被谁使用：DiaryGenerator、伙伴 Tab 旅行日记列表。
//

import Foundation
import SwiftData

/// 日记类型。
enum DiaryType: String, Codable {
    case auto
    case milestone
    /// 走完整条线路。
    /// 独立成一种类型（而不是复用 milestone）：里程碑类型按"每天一条"去重，
    /// 若与"到达节点"共用，则同一天先到达节点、随后走完整条线路时，完成日记会被节点日记挡掉。
    case routeFinish

    var title: String {
        switch self {
        case .auto: return "日常记录"
        case .milestone: return "里程碑"
        case .routeFinish: return "完成线路"
        }
    }
}

@Model
final class CompanionDiary {
    var id: UUID
    var date: Date
    /// 类型原始值（持久化字段）。
    var typeRaw: String
    var content: String
    var createdAt: Date

    var companion: Companion
    var route: Route

    var type: DiaryType {
        get { DiaryType(rawValue: typeRaw) ?? .auto }
        set { typeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        date: Date = .now,
        type: DiaryType,
        content: String,
        createdAt: Date = .now,
        companion: Companion,
        route: Route
    ) {
        self.id = id
        self.date = date
        self.typeRaw = type.rawValue
        self.content = content
        self.createdAt = createdAt
        self.companion = companion
        self.route = route
    }
}
