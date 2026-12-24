//
//  Companion.swift
//  StepJoy
//
//  职责：同行小伙伴主模型（身份、性格、行进模式、强度）。
//  依赖：SwiftData、CompanionRouteProgress。
//  被谁使用：CompanionProgressCalculator、CompanionMoodEngine、UI 层。
//

import Foundation
import SwiftData

/// 伙伴类型（形象区分）。
enum CompanionType: String, Codable, CaseIterable {
    case fox
    case bear

    var displayName: String {
        switch self {
        case .fox: return "阿步"
        case .bear: return "团团"
        }
    }

    var emoji: String {
        switch self {
        case .fox: return "🦊"
        case .bear: return "🐻"
        }
    }

    /// 该形象的默认性格（性格可在选择器里单独调整，这里只作为初始值）。
    var defaultPersonality: CompanionPersonality {
        switch self {
        case .fox: return .energetic
        case .bear: return .gentle
        }
    }

    /// 该形象的默认每日强度。
    var defaultDailySteps: Int { defaultPersonality.defaultDailySteps }
}

/// 伙伴性格（影响对话语气和默认强度）。
enum CompanionPersonality: String, Codable, CaseIterable {
    case energetic
    case gentle

    var title: String {
        switch self {
        case .energetic: return "活泼好胜"
        case .gentle: return "温和沉稳"
        }
    }

    var defaultDailySteps: Int {
        switch self {
        case .energetic: return 6000
        case .gentle: return 3000
        }
    }

    /// 一句话说明（伙伴选择器里展示）。
    var blurb: String {
        switch self {
        case .energetic: return "话多、爱较劲"
        case .gentle: return "安静、慢慢陪跑"
        }
    }
}

/// 伙伴行进模式。
enum CompanionMode: String, Codable, CaseIterable {
    case fixed
    case shadow

    var title: String {
        switch self {
        case .fixed: return "固定节奏"
        case .shadow: return "影子模式"
        }
    }
}

@Model
final class Companion {
    var id: UUID
    var name: String
    /// 类型原始值（持久化字段）。
    var typeRaw: String
    /// 性格原始值（持久化字段）。
    var personalityRaw: String
    /// 模式原始值（持久化字段）。
    var modeRaw: String
    /// 固定模式下的每日目标步数；影子模式下忽略此字段。
    var dailySteps: Int
    var isActive: Bool
    var createdAt: Date
    var outfit = "plain"

    @Relationship(deleteRule: .cascade, inverse: \CompanionRouteProgress.companion)
    var progresses: [CompanionRouteProgress]


    @Relationship(deleteRule: .cascade, inverse: \OvertakeEvent.companion)
    var overtakeEvents: [OvertakeEvent]

    @Relationship(deleteRule: .cascade, inverse: \CompanionDiary.companion)
    var diaries: [CompanionDiary]

    var type: CompanionType {
        get { CompanionType(rawValue: typeRaw) ?? .fox }
        set { typeRaw = newValue.rawValue }
    }

    var personality: CompanionPersonality {
        get { CompanionPersonality(rawValue: personalityRaw) ?? .energetic }
        set { personalityRaw = newValue.rawValue }
    }

    var mode: CompanionMode {
        get { CompanionMode(rawValue: modeRaw) ?? .fixed }
        set { modeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        name: String,
        type: CompanionType,
        personality: CompanionPersonality,
        mode: CompanionMode,
        dailySteps: Int,
        isActive: Bool = true,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.typeRaw = type.rawValue
        self.personalityRaw = personality.rawValue
        self.modeRaw = mode.rawValue
        self.dailySteps = dailySteps
        self.isActive = isActive
        self.createdAt = createdAt
        self.progresses = []
        self.overtakeEvents = []
        self.diaries = []
    }
}

// MARK: - 每日强度（固定节奏模式）

extension Companion {
    /// 预设强度档位（步/天）。选择器展示这几档，超出该列表的 dailySteps 视为自定义强度。
    static let intensityPresets = [3000, 6000, 10000, 15000]

    /// 自定义强度的允许区间：500 – 60000 步/天（约 0.35 – 42 km/天）。
    static let intensityRange: ClosedRange<Int> = 500...60_000

    /// 是否为预设档位以外的自定义强度。
    static func isCustomIntensity(_ dailySteps: Int) -> Bool {
        !intensityPresets.contains(dailySteps)
    }

    /// 把任意输入收敛到允许区间；无法解析为数字时返回 nil（保持原值）。
    static func normalizedIntensity(from text: String) -> Int? {
        // 千分位分隔符、空格等一律忽略，只保留数字。
        let digits = text.filter { $0.isASCII && $0.isNumber }
        guard let value = Int(digits), value > 0 else { return nil }
        return min(max(value, intensityRange.lowerBound), intensityRange.upperBound)
    }
}
