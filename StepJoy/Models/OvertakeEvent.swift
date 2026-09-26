//
//  OvertakeEvent.swift
//  StepJoy
//
//  职责：超越事件记录（用户超越伙伴 / 伙伴超越用户），用于战绩统计和超越记录展示。
//  依赖：SwiftData、Companion、Route。
//  被谁使用：OvertakeDetector、伙伴 Tab 超越记录。
//

import Foundation
import SwiftData

/// 超越事件类型。
enum OvertakeType: String, Codable {
    case userOvertakes
    case companionOvertakes

    var title: String {
        switch self {
        case .userOvertakes: return "你超越了伙伴"
        case .companionOvertakes: return "伙伴超过了你"
        }
    }
}

@Model
final class OvertakeEvent {
    var id: UUID
    var date: Date
    /// 类型原始值（持久化字段）。
    var typeRaw: String
    var userDistance: Double
    var companionDistance: Double

    var companion: Companion
    var route: Route

    var type: OvertakeType {
        get { OvertakeType(rawValue: typeRaw) ?? .userOvertakes }
        set { typeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        date: Date = .now,
        type: OvertakeType,
        userDistance: Double,
        companionDistance: Double,
        companion: Companion,
        route: Route
    ) {
        self.id = id
        self.date = date
        self.typeRaw = type.rawValue
        self.userDistance = userDistance
        self.companionDistance = companionDistance
        self.companion = companion
        self.route = route
    }
}
