//
//  CompanionDialogueEngine.swift
//  StepJoy
//
//  职责：伙伴对话引擎，根据场景（领先/落后/接近/超越/到达节点等）生成对话文案。
//  依赖：Companion、CompanionMood、CompanionDialogues.json。
//  被谁使用：HomeTab、CompanionTab、对话气泡组件。
//

import Foundation

/// 对话触发场景。
enum DialogueScene: String, CaseIterable {
    case morningGreeting      // 早晨问候
    case userAhead            // 用户领先
    case companionAhead       // 伙伴领先
    case closeRace            // 并驾齐驱（差距 < 50m）
    case userOvertakes        // 用户刚超越伙伴
    case companionOvertakes   // 伙伴刚超越用户
    case reachNode            // 到达节点
    case finishLine           // 到达终点
    case longNoExercise       // 久未运动
    case eveningReminder      // 晚间提醒
    case idleChat             // 闲聊

    var title: String {
        switch self {
        case .morningGreeting: return "早晨问候"
        case .userAhead: return "用户领先"
        case .companionAhead: return "伙伴领先"
        case .closeRace: return "并驾齐驱"
        case .userOvertakes: return "用户超越"
        case .companionOvertakes: return "伙伴超越"
        case .reachNode: return "到达节点"
        case .finishLine: return "到达终点"
        case .longNoExercise: return "久未运动"
        case .eveningReminder: return "晚间提醒"
        case .idleChat: return "闲聊"
        }
    }
}

/// 伙伴对话引擎。
struct CompanionDialogueEngine {

    /// 根据场景和伙伴性格生成对话文案。
    ///
    /// - Parameter variantOffset: 在该场景候选中向后偏移几句（首页"点气泡换一句"用）。
    ///   0 表示当天稳定挑中的那句；超出候选数会自动回绕，负偏移同样安全。
    func dialogue(
        for scene: DialogueScene,
        companion: Companion,
        nodeName: String? = nil,
        variantOffset: Int = 0
    ) -> String {
        let lines = dialogueLines(for: scene, companion: companion, nodeName: nodeName)
        guard let index = stableIndex(count: lines.count, scene: scene, personality: companion.personality) else {
            return defaultDialogue(for: scene, companion: companion, nodeName: nodeName)
        }
        return lines[wrap(index + variantOffset, count: lines.count)]
    }

    /// 同一场景下的全部候选话术（已代入 {node} 占位）。
    ///
    /// 首页"点一下换一句"就是在这组里循环。只有一句时（JSON 缺失、走内置兜底）
    /// 外层不应提供点击入口，否则点了没反应，像坏了一样。
    func dialogueLines(for scene: DialogueScene, companion: Companion, nodeName: String? = nil) -> [String] {
        if let lines = dialogueLinesFromJSON(scene: scene, personality: companion.personality, nodeName: nodeName),
           !lines.isEmpty {
            return lines
        }
        return [defaultDialogue(for: scene, companion: companion, nodeName: nodeName)]
    }

    /// 根据相对位置判断场景。首页话术、气泡换句、桌面组件快照共用同一判定，避免三处口径漂移。
    func sceneForPosition(
        userDistance: Double,
        companionDistance: Double,
        isNewOvertake: Bool = false
    ) -> DialogueScene {
        let state = CompanionGap.state(userDistance: userDistance, companionDistance: companionDistance)
        if isNewOvertake {
            return state.isUserAhead ? .userOvertakes : .companionOvertakes
        }
        switch state.side {
        case .tied: return .closeRace
        case .user: return .userAhead
        case .companion: return .companionAhead
        }
    }

    /// 根据相对位置自动判断场景并生成对话。
    func dialogueForPosition(
        userDistance: Double,
        companionDistance: Double,
        companion: Companion,
        isNewOvertake: Bool = false,
        variantOffset: Int = 0
    ) -> String {
        dialogue(
            for: sceneForPosition(
                userDistance: userDistance,
                companionDistance: companionDistance,
                isNewOvertake: isNewOvertake
            ),
            companion: companion,
            variantOffset: variantOffset
        )
    }

    // MARK: - JSON 资源读取

    /// 对话资源只解析一次：引擎会在多个页面的渲染路径里被调用，避免重复读盘 + 解析 JSON。
    private static var cachedDialogues: [String: Any]?

    /// 从 JSON 资源读取某场景的全部候选文案（含 {node} 代入）。
    private func dialogueLinesFromJSON(
        scene: DialogueScene,
        personality: CompanionPersonality,
        nodeName: String?
    ) -> [String]? {
        let json: [String: Any]
        if let cached = Self.cachedDialogues {
            json = cached
        } else if let url = Bundle.main.url(forResource: "CompanionDialogues", withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            Self.cachedDialogues = parsed
            json = parsed
        } else {
            return nil
        }

        guard let personalityDict = json[personality.rawValue] as? [String: Any],
              let dialogues = personalityDict[scene.rawValue] as? [String] else {
            return nil
        }
        // 文案里可以用 {node} 占位（目前只有「到达节点」场景用到）：代入实际站名，
        // 拿不到站名时退回"下一站"，与内置默认文案的口径保持一致。
        return dialogues.map { line in
            guard line.contains("{node}") else { return line }
            return line.replacingOccurrences(of: "{node}", with: nodeName ?? "下一站")
        }
    }

    /// 按「性格 + 场景 + 自然日」稳定挑选的起始下标。
    ///
    /// 为什么不用 `randomElement()`：首页每次步数同步（走路时每几百毫秒一次）都会重新求值 body，
    /// 随机取词会让同一场景下的台词不停跳变，用户看到的是"伙伴说话一直在变"。
    /// 按日稳定后，一天之内同一场景默认只说同一句，换场景或跨天才换（顺带让截图可复现）；
    /// 想换的用户可以点气泡，通过 `variantOffset` 在候选里前后挪。
    private func stableIndex(
        count: Int,
        scene: DialogueScene,
        personality: CompanionPersonality
    ) -> Int? {
        guard count > 0 else { return nil }
        // FNV-1a：跨进程稳定（不能用 Swift 的 hashValue，它每个进程都会变）。
        let key = "\(personality.rawValue)|\(scene.rawValue)|\(Self.dayKeyFormatter.string(from: .now))"
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in key.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        return Int(hash % UInt64(count))
    }

    /// 回绕取模：偏移量可能为负或超过候选数，取模后必须落在 0..<count。
    private func wrap(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((index % count) + count) % count
    }

    /// 自然日键（本地时区），用于"同一天同一句"的稳定挑选。
    private static let dayKeyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd"
        return formatter
    }()

    // MARK: - 内置默认文案

    private func defaultDialogue(for scene: DialogueScene, companion: Companion, nodeName: String?) -> String {
        let isEnergetic = companion.personality == .energetic

        switch scene {
        case .morningGreeting:
            return isEnergetic ? "早啊！新的一天，冲！" : "早上好，今天也一起慢慢走吧。"
        case .userAhead:
            return isEnergetic ? "你走得好快！等等我呀～" : "你领先了，我会跟上的。"
        case .companionAhead:
            return isEnergetic ? "嘿嘿，我在前面等你哦！" : "我先走一步啦，不着急。"
        case .closeRace:
            return isEnergetic ? "哇，我们并排了！好有默契！" : "我们走得差不多呢。"
        case .userOvertakes:
            return isEnergetic ? "被你超过了！好厉害！" : "你超过我了，真棒。"
        case .companionOvertakes:
            return isEnergetic ? "我超过你啦！加油追上来！" : "我先走了，慢慢来。"
        case .reachNode:
            let name = nodeName ?? "下一站"
            return isEnergetic ? "到\(name)了！好开心！" : "到达\(name)了，休息一下吧。"
        case .finishLine:
            return isEnergetic ? "我们到终点啦！太棒了！" : "终于到终点了，辛苦了。"
        case .longNoExercise:
            return isEnergetic ? "好久没见你走路了，快来一起动起来！" : "最近没怎么走路呢，慢慢恢复就好。"
        case .eveningReminder:
            return isEnergetic ? "晚上好！今天走了多少步啦？" : "晚上了，今天的目标完成了吗？"
        case .idleChat:
            return isEnergetic ? "今天天气不错，适合走路！" : "路上的风景真好。"
        }
    }
}
