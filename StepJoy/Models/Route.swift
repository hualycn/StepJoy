//
//  Route.swift
//  StepJoy
//
//  职责：线路实体（名称、描述、图标、总长、难度、章节归属），通过 RouteSegment 关联节点。
//  依赖：SwiftData、RouteSegment、RouteProgress。
//  被谁使用：RouteProviding 实现、SeedDataImporter、MainViewModel。
//

import Foundation
import SwiftData

/// 长线路章节归属：父线路名 + 章序。
/// 超长线路被切成多条可单独选择的章节线路（见 SeedData.chapterRoutes），
/// 章节需要知道自己属于哪条线路、排第几章，才能在线路库里聚合展示并按顺序排列。
struct RouteChapterInfo: Hashable {
    /// 父线路名称（与父线路 Route.name 完全一致）
    let parentName: String
    /// 章序（从 1 开始）
    let index: Int
    /// 该线路一共切成几章
    let count: Int
}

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
    @Attribute(.unique) var name: String
    var summary: String
    var emoji: String
    var totalDistance: Double
    /// 难度原始值（持久化字段）。计算属性 `difficulty` 提供类型安全访问。
    var difficultyRaw: String
    /// 所属父线路名（仅长线路章节有值，普通线路为空字符串）。
    var seriesName: String = ""
    /// 章序（从 1 开始；0 表示这不是一条章节线路）。
    var chapterIndex: Int = 0
    /// 章节总数（0 表示这不是一条章节线路）。
    var chapterCount: Int = 0
    @Relationship(deleteRule: .cascade, inverse: \RouteSegment.route)
    var segments: [RouteSegment]
    @Relationship(deleteRule: .cascade, inverse: \RouteProgress.route)
    var progress: RouteProgress?

    var difficulty: RouteDifficulty {
        get { RouteDifficulty(rawValue: difficultyRaw) ?? .moderate }
        set { difficultyRaw = newValue.rawValue }
    }

    /// 章节归属信息；普通线路为 nil。
    var chapterInfo: RouteChapterInfo? {
        guard chapterIndex > 0, !seriesName.isEmpty else { return nil }
        return RouteChapterInfo(parentName: seriesName, index: chapterIndex, count: chapterCount)
    }

    /// 章节短标题（如"兰州→武威"）。
    /// 章节线路名的格式由 SeedData 统一生成（"父线路名·第1/4章 兰州→武威"），
    /// 这里按同一格式取出后半段；命名不匹配时回退为完整线路名，不会显示空白。
    var chapterTitle: String {
        guard let info = chapterInfo else { return name }
        let prefix = "\(info.parentName)·第\(info.index)/\(info.count)章 "
        return name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : name
    }

    /// 整条线路完成度 0...1（全 App 与桌面组件共用的唯一口径）。
    /// 分子 = 用户累计里程 doneDistance，分母 = 线路总长 totalDistance。
    /// 刻意不用「末节点 distanceFromStart」当分母：那是路段关系的推导值，
    /// 一旦 segments 未加载会算出 0，而 totalDistance 是线路模型上的存储值，永远可用。
    func overallProgressFraction(doneDistance: Double) -> Double {
        guard totalDistance > 0 else { return 0 }
        return min(max(doneDistance / totalDistance, 0), 1)
    }

    init(
        id: UUID = UUID(),
        name: String,
        summary: String = "",
        emoji: String = "🚶",
        totalDistance: Double,
        difficulty: RouteDifficulty = .moderate,
        chapterInfo: RouteChapterInfo? = nil
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.emoji = emoji
        self.totalDistance = totalDistance
        self.difficultyRaw = difficulty.rawValue
        self.seriesName = chapterInfo?.parentName ?? ""
        self.chapterIndex = chapterInfo?.index ?? 0
        self.chapterCount = chapterInfo?.count ?? 0
        self.segments = []
        self.progress = nil
    }
}
