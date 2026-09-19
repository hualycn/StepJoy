//
//  Route.swift
//  StepJoy
//
//  职责：线路实体（名称、描述、图标、总长、难度），通过 RouteSegment 关联节点。
//  依赖：SwiftData、RouteSegment、RouteProgress。
//  被谁使用：RouteProviding 实现、SeedDataImporter、MainViewModel。
//

import Foundation
import SwiftData

/// 线路难度。按总里程划分：轻松（短途）/ 适中（中距离）/ 挑战（长距离）。
/// 持久化用 rawValue 字符串存储，新增字段带默认值以支持 SwiftData 轻量迁移。
enum RouteDifficulty: String, Codable, CaseIterable, Comparable {
    case easy
    case moderate
    case hard

    var title: String {
        switch self {
        case .easy: "轻松"
        case .moderate: "适中"
        case .hard: "挑战"
        }
    }

    var symbol: String {
        switch self {
        case .easy: "🌿"
        case .moderate: "🔥"
        case .hard: "⛰️"
        }
    }

    private var sortOrder: Int {
        switch self {
        case .easy: 0
        case .moderate: 1
        case .hard: 2
        }
    }

    static func < (lhs: RouteDifficulty, rhs: RouteDifficulty) -> Bool {
        lhs.sortOrder < rhs.sortOrder
    }
}

@Model
final class Route {
    var id: UUID
    var name: String
    var summary: String
    var emoji: String
    var totalDistance: Double
    /// 难度原始值（持久化字段）。计算属性 `difficulty` 提供类型安全访问。
    var difficultyRaw: String
    @Relationship(deleteRule: .cascade, inverse: \RouteSegment.route)
    var segments: [RouteSegment]
    @Relationship(deleteRule: .cascade, inverse: \RouteProgress.route)
    var progress: RouteProgress?

    var difficulty: RouteDifficulty {
        get { RouteDifficulty(rawValue: difficultyRaw) ?? .moderate }
        set { difficultyRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        name: String,
        summary: String = "",
        emoji: String = "🚶",
        totalDistance: Double,
        difficulty: RouteDifficulty = .moderate
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.emoji = emoji
        self.totalDistance = totalDistance
        self.difficultyRaw = difficulty.rawValue
        self.segments = []
        self.progress = nil
    }
}
