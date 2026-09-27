//
//  CompanionViews.swift
//  StepJoy / StepJoyWidget 共用
//
//  职责：「伙伴差距」组件的各个 family 视图（小 / 中 / 锁屏圆 / 锁屏矩形 / 锁屏行内）。
//  依赖：SwiftUI、WidgetTheme、WidgetSnapshot、WidgetCommonViews。
//  被谁使用：CompanionWidget（组件扩展）、App 的 DEBUG 组件预览页。
//
//  设计口径（见 docs/桌面组件功能方案.md 4.3）：只回答"谁在前面、差多少"。
//  领先/落后必须同时有箭头与文字——锁屏是单色渲染，颜色不能承担唯一语义。
//

import SwiftUI

// MARK: - 小尺寸

struct CompanionSmallView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        if let companion = snapshot.companion {
            content(companion)
        } else {
            WidgetNoCompanionView()
        }
    }

    private func content(_ companion: CompanionSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Text(companion.emoji)
                    .font(.system(size: 19))
                Text(companion.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(WidgetTheme.ink)
                    .lineLimit(1)
                Spacer(minLength: 2)
                CompanionStateChip(companion: companion)
            }

            Spacer(minLength: 2)

            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(CompanionGapText.value(companion))
                    .font(.system(size: 27, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(companion.isCompanionAhead ? WidgetTheme.accentText : WidgetTheme.leadGreen)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(CompanionGapText.unit(companion))
                    .font(.system(size: WidgetFont.title))
                    .foregroundStyle(WidgetTheme.inkSoft)
            }

            Spacer(minLength: 2)

            WidgetDualRail(userFraction: userFraction(companion), companionFraction: companionFraction(companion), height: 16)

            Spacer(minLength: 2)

            Text(companion.stateText)
                .font(.system(size: WidgetFont.footnote))
                .foregroundStyle(WidgetTheme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

// MARK: - 中尺寸

struct CompanionMediumView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        if let companion = snapshot.companion {
            content(companion)
        } else {
            WidgetNoCompanionView()
        }
    }

    private func content(_ companion: CompanionSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(companion.emoji)
                    .font(.system(size: 20))
                Text(companion.name)
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(WidgetTheme.ink)
                    .lineLimit(1)
                CompanionStateChip(companion: companion)
                Spacer(minLength: 4)
                Text(companion.gapText)
                    .font(.system(size: 15, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(companion.isCompanionAhead ? WidgetTheme.accentText : WidgetTheme.leadGreen)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            WidgetDualRail(userFraction: userFraction(companion), companionFraction: companionFraction(companion), height: 18)

            HStack(spacing: 6) {
                Text("你 \(Formatters.kilometers(companion.userDistanceM)) km")
                Spacer(minLength: 4)
                Text("\(companion.name) \(Formatters.kilometers(companion.distanceM)) km")
            }
            .font(.system(size: WidgetFont.caption))
            .foregroundStyle(WidgetTheme.inkSoft)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)

            Divider().overlay(WidgetTheme.track)

            Text("💬「\(companion.dialogue)」")
                .font(.system(size: WidgetFont.footnote))
                .foregroundStyle(WidgetTheme.inkSoft)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - 锁屏

struct CompanionAccessoryCircularView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        if let companion = snapshot.companion {
            VStack(spacing: 0) {
                Text(companion.emoji)
                    .font(.system(size: 17))
                Text(CompanionGapText.short(companion))
                    .font(.system(size: 10, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        } else {
            Image(systemName: "pawprint")
                .font(.system(size: 18))
        }
    }
}

struct CompanionAccessoryRectangularView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        if let companion = snapshot.companion {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(companion.emoji) \(companion.name) \(companion.gapText)")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                WidgetDualRail(userFraction: userFraction(companion), companionFraction: companionFraction(companion), height: 14)
                Text("你 \(Formatters.kilometers(companion.userDistanceM)) km · \(companion.name) \(Formatters.kilometers(companion.distanceM)) km")
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text("挑个伙伴陪你走")
                .font(.system(size: 13, weight: .semibold))
        }
    }
}

struct CompanionAccessoryInlineView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        Text(text)
    }

    private var text: String {
        guard let companion = snapshot.companion else { return "步里 · 挑个伙伴陪你走" }
        if companion.gapM.magnitude < 50 { return "\(companion.name)和你并驾齐驱" }
        return "\(companion.name)\(companion.gapText)"
    }
}

// MARK: - 共用零件

/// 状态胶囊：箭头 + 文字，不依赖颜色表达领先/落后。
struct CompanionStateChip: View {
    let companion: CompanionSnapshot

    var body: some View {
        Text(text)
            .font(.system(size: WidgetFont.caption, weight: .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(tint.opacity(0.16))
            .clipShape(Capsule())
            .lineLimit(1)
    }

    private var text: String {
        if companion.gapM.magnitude < 50 { return "⚡ 并肩" }
        return companion.gapM > 0 ? "▲ 领先你" : "▼ 你领先"
    }

    private var tint: Color {
        if companion.gapM.magnitude < 50 { return WidgetTheme.accentText }
        return companion.gapM > 0 ? WidgetTheme.accentText : WidgetTheme.leadGreen
    }
}

/// 差距数值的展示拆分（大数字 + 单位）。
enum CompanionGapText {
    static func value(_ companion: CompanionSnapshot) -> String {
        let distance = companion.gapM.magnitude
        if distance < 1000 { return "\(Int(distance.rounded()))" }
        return String(format: "%.1f", distance / 1000)
    }

    static func unit(_ companion: CompanionSnapshot) -> String {
        companion.gapM.magnitude < 1000 ? "m" : "km"
    }

    /// 锁屏圆形用的紧凑文案（如「▲1.2km」）。
    static func short(_ companion: CompanionSnapshot) -> String {
        if companion.gapM.magnitude < 50 { return "⚡" }
        let symbol = companion.gapM > 0 ? "▲" : "▼"
        return "\(symbol)\(value(companion))\(unit(companion))"
    }
}

// MARK: - 位置比例

private func userFraction(_ companion: CompanionSnapshot) -> Double {
    guard companion.routeTotalM > 0 else { return 0 }
    return min(max(companion.userDistanceM / companion.routeTotalM, 0), 1)
}

private func companionFraction(_ companion: CompanionSnapshot) -> Double {
    guard companion.routeTotalM > 0 else { return 0 }
    return min(max(companion.distanceM / companion.routeTotalM, 0), 1)
}
