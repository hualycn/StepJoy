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

    var title: String {
        switch self {
        case .auto: return "日常记录"
        case .milestone: return "里程碑"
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
