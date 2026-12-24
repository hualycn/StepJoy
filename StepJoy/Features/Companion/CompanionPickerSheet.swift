//
//  CompanionPickerSheet.swift
//  StepJoy
//
//  职责：伙伴选择页（选择伙伴形象 + 性格 + 行进模式 + 强度）。
//       强度提供 4 档预设 + 自定义输入（任意 500–60000 步/天）。
//       同时承担"更换/调整伙伴"：传入 initial 时回填当前配置，按钮文案改为保存。
//  版式：区块间距 16、卡片内边距 10，形象/性格/模式都改成并排卡片；
//      确认按钮紧随内容（不吸底），内容高度变化时按钮自然跟随，不会顶到 home 指示条。
//  依赖：Companion（含强度预设/区间）、CompanionType、CompanionPersonality、CompanionMode。
//  被谁使用：首次引导、设置页、伙伴 Tab 空状态。
//

import SwiftUI

struct CompanionPickerSheet: View {
    /// 当前已启用的伙伴（nil 表示首次选择）；用于回填配置，避免用户重复设置。
    let initial: Companion?
    /// 用户昨天步数：影子模式的输入门槛。nil 或 0 表示"没有昨天的原始步数记录"，
    /// 此时不允许选择影子模式（否则伙伴当天无数据、只能原地休息）。
    let yesterdaySteps: Int?
    let onSelect: (Companion) -> Void
    let onCancel: () -> Void

    @State private var selectedType: CompanionType
    @State private var selectedPersonality: CompanionPersonality
    @State private var selectedMode: CompanionMode
    @State private var selectedSteps: Int
    @State private var showShadowHint = false
    @State private var showShadowUnavailableHint = false
    @State private var showCustomSteps = false
    @State private var customStepsText = ""
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .footnote) private var optionWidth: CGFloat = 122
    @ScaledMetric(relativeTo: .footnote) private var stepWidth: CGFloat = 58

    private let stepOptions = Companion.intensityPresets

    private var isEditing: Bool { initial != nil }

    /// 影子模式是否可选：必须有"昨天读到的原始步数记录且大于 0"。
    private var canUseShadowMode: Bool { (yesterdaySteps ?? 0) > 0 }

    /// 当前选中强度是否为自定义档（不在预设里）。
    private var isCustomSteps: Bool { Companion.isCustomIntensity(selectedSteps) }

    init(
        initial: Companion? = nil,
        yesterdaySteps: Int? = nil,
        onSelect: @escaping (Companion) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.initial = initial
        self.yesterdaySteps = yesterdaySteps
        self.onSelect = onSelect
        self.onCancel = onCancel
        _selectedType = State(initialValue: initial?.type ?? .fox)
        _selectedPersonality = State(initialValue: initial?.personality ?? .energetic)
        _selectedMode = State(initialValue: initial?.mode ?? .fixed)
        _selectedSteps = State(initialValue: initial?.dailySteps ?? 6000)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    typeSection
                    personalitySection
                    modeSection
                    if selectedMode == .fixed { intensitySection }
                    confirmButton
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 16)
                .frame(maxWidth: 580)
                .frame(maxWidth: .infinity)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onCancel) { Label("取消", systemImage: "xmark") }
                        .accessibilityLabel("取消")
                }
            }
            .alert("影子模式提示", isPresented: $showShadowHint) {
                Button("取消", role: .cancel) { }
                Button("仍要开启") {
                    selectedMode = .shadow
                }
            } message: {
                Text("影子模式下，伙伴会走你昨天的步数（\(Formatters.steps(yesterdaySteps ?? 0)) 步）。建议先使用一天，了解自己的运动节奏后再开启。")
            }
            .alert("昨天没有步数记录", isPresented: $showShadowUnavailableHint) {
                Button("好", role: .cancel) { }
            } message: {
                Text("影子模式要走你昨天的步数，目前还没读到昨天的步数记录（或昨天是 0 步）。先带上手机走一天，明天再来开启吧。")
            }
            .alert("自定义每日强度", isPresented: $showCustomSteps) {
                TextField("输入步数", text: $customStepsText)
                    .keyboardType(.numberPad)
                Button("取消", role: .cancel) { }
                Button("确定") {
                    if let steps = Companion.normalizedIntensity(from: customStepsText) {
                        selectedSteps = steps
                    }
                }
            } message: {
                Text("请输入 \(Companion.intensityRange.lowerBound) – \(Companion.intensityRange.upperBound) 之间的步数，伙伴会按这个强度每天推进。")
            }
        }
    }

    // MARK: - 各区块

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(isEditing ? "调整你的同行伙伴" : "选择你的同行伙伴")
                .font(.themePageTitle)
            Text("它会和你走同一条线路，用进度激励你运动")
                .font(.themeFootnote)
                .foregroundStyle(Color.themeSecondaryText)
        }
    }

    /// 伙伴形象：两张卡片并排，emoji 与名字同一行，比原来的"三行竖排"矮一截。
    private var typeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("伙伴形象")
            LazyVGrid(columns: columns(minimumWidth: optionWidth), spacing: 10) {
                ForEach(CompanionType.allCases, id: \.self) { type in
                    CompanionTypeCard(type: type, isSelected: selectedType == type) {
                        select(type)
                    }
                }
            }
        }
    }

    /// 切换形象：性格与强度只在"用户没动过"时才跟着换新形象的默认值。
    /// 用户手动选过的性格、设过的强度（尤其自定义值）都必须保留——
    /// 此前强度做了保护、性格却没有，用户选好"温和沉稳"后换个形象就被悄悄改回去。
    private func select(_ type: CompanionType) {
        guard type != selectedType else { return }
        let wasDefaultIntensity = selectedSteps == selectedType.defaultDailySteps
        let wasDefaultPersonality = selectedPersonality == selectedType.defaultPersonality
        selectedType = type
        if wasDefaultPersonality {
            selectedPersonality = type.defaultPersonality
        }
        if wasDefaultIntensity {
            selectedSteps = type.defaultDailySteps
        }
    }

    /// 性格：影响伙伴台词语气与默认强度档位；影子模式的目标跟着用户昨天的实际步数走，与性格无关。
    /// 此前它由形象硬绑定、界面上却当成配置展示（"活泼好胜 · 固定节奏"），用户看得见却改不了。
    private var personalitySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("性格")
            LazyVGrid(columns: columns(minimumWidth: optionWidth), spacing: 10) {
                ForEach(CompanionPersonality.allCases, id: \.self) { personality in
                    PersonalityCard(personality: personality, isSelected: selectedPersonality == personality) {
                        selectedPersonality = personality
                    }
                }
            }
        }
    }

    private var modeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("行进模式")
            LazyVGrid(columns: columns(minimumWidth: optionWidth), spacing: 10) {
                ForEach(CompanionMode.allCases, id: \.self) { mode in
                    ModeCard(
                        mode: mode,
                        isSelected: selectedMode == mode,
                        isEnabled: mode != .shadow || canUseShadowMode,
                        yesterdaySteps: yesterdaySteps
                    ) {
                        if mode == .shadow {
                            if canUseShadowMode {
                                showShadowHint = true
                            } else {
                                showShadowUnavailableHint = true
                            }
                        } else {
                            selectedMode = mode
                        }
                    }
                }
            }
        }
    }

    /// 强度：4 档预设 + 自定义输入（仅固定模式）。
    private var intensitySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("每日强度")
            LazyVGrid(columns: columns(minimumWidth: stepWidth), spacing: 8) {
                ForEach(stepOptions, id: \.self) { steps in
                    StepOptionCard(steps: steps, isSelected: selectedSteps == steps) {
                        selectedSteps = steps
                    }
                }
            }
            // 自定义强度：预设档位之外的任意步数，和预设一样只存 dailySteps。
            CustomStepCard(
                steps: isCustomSteps ? selectedSteps : nil,
                onTap: {
                    // 回填当前强度：已自定义就改现有值，用预设则以该档位为起点微调。
                    customStepsText = String(selectedSteps)
                    showCustomSteps = true
                }
            )
        }
    }

    private func columns(minimumWidth: CGFloat) -> [GridItem] {
        [GridItem(typeSize.isAccessibilitySize ? .flexible() : .adaptive(minimum: minimumWidth), spacing: 10)]
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.themeBody.weight(.semibold))
            .foregroundStyle(Color.themePrimaryText)
    }

    /// 确认按钮：排在内容末尾（不吸底）。整页压缩后它落在屏幕中部偏下，不再被 home 指示条压住。
    private var confirmButton: some View {
        Button {
            let companion = Companion(
                name: selectedType.displayName,
                type: selectedType,
                personality: selectedPersonality,
                mode: selectedMode,
                dailySteps: selectedSteps
            )
            onSelect(companion)
        } label: {
            Text(isEditing ? "保存设置" : "开始同行")
                .font(.themeBody.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Color.themeAccentFill)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
        }
        .padding(.top, 4)
    }
}

// MARK: - 子组件

private struct CompanionTypeCard: View {
    let type: CompanionType
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 3) {
                HStack(spacing: 6) {
                    Text(type.emoji)
                        .font(.system(size: 26))
                    Text(type.displayName)
                        .font(.themeBody.weight(.semibold))
                        .foregroundStyle(Color.themePrimaryText)
                }
                // 性格已可单独选择，形象卡只说明默认强度，避免两处都在讲性格。
                Text("默认 \(Formatters.steps(type.defaultDailySteps)) 步/天")
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeSecondaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(isSelected ? Color.themeAccent.opacity(0.1) : Color.themeSubtleFill)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .stroke(isSelected ? Color.themeAccent : Color.clear, lineWidth: 2)
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            "\(type.displayName)，默认每日 \(Formatters.steps(type.defaultDailySteps)) 步"
            + (isSelected ? "，已选择" : "")
        )
    }
}

private struct PersonalityCard: View {
    let personality: CompanionPersonality
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(personality.title)
                        .font(.themeBody.weight(.semibold))
                        .foregroundStyle(Color.themePrimaryText)
                    Spacer(minLength: 0)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.themeAccentText)
                    }
                }
                Text(personality.blurb)
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(isSelected ? Color.themeAccent.opacity(0.1) : Color.themeSubtleFill)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .stroke(isSelected ? Color.themeAccent : Color.clear, lineWidth: 2)
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            "\(personality.title)，\(personality.blurb)" + (isSelected ? "，已选择" : "")
        )
    }
}

private struct ModeCard: View {
    let mode: CompanionMode
    let isSelected: Bool
    /// 能否选择该模式。影子模式需要有"昨天读到的原始步数记录且 > 0"。
    let isEnabled: Bool
    /// 用户昨天步数（影子模式文案里带上具体数值）。
    let yesterdaySteps: Int?
    let onTap: () -> Void

    var body: some View {
        Button {
            onTap()
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(mode.title)
                        .font(.themeBody.weight(.semibold))
                        .foregroundStyle(isEnabled ? Color.themePrimaryText : Color.themeTertiaryText)
                    Spacer(minLength: 0)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.themeAccentText)
                    } else if !isEnabled {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.themeTertiaryText)
                    }
                }
                Text(subtitle)
                    .font(.themeCaption)
                    .foregroundStyle(isEnabled ? Color.themeSecondaryText : Color.themeTertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(isSelected ? Color.themeAccent.opacity(0.1) : Color.themeSubtleFill)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .stroke(isSelected ? Color.themeAccent : Color.clear, lineWidth: 2)
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mode.title)，\(subtitle)")
    }

    /// 模式说明：影子模式有数据时直接显示昨天步数，数据不足时说明为什么不能选。
    private var subtitle: String {
        switch mode {
        case .fixed:
            return "按固定步数每天行进"
        case .shadow:
            guard isEnabled else { return "昨天没有步数记录，暂不可选" }
            return "走你昨天的步数（\(Formatters.steps(yesterdaySteps ?? 0)) 步）"
        }
    }
}

private struct StepOptionCard: View {
    let steps: Int
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 4) {
                Text("\(steps / 1000)k")
                    .font(.themeSectionTitle)
                Text("步/天")
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeSecondaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(isSelected ? Color.themeAccent.opacity(0.1) : Color.themeSubtleFill)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.themeAccent : Color.clear, lineWidth: 2)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

/// 自定义强度入口：选中的预设之外，允许输入任意步数。
/// `steps` 为 nil 表示当前用的是预设档位；非 nil 时展示该自定义值并标记选中。
private struct CustomStepCard: View {
    let steps: Int?
    let onTap: () -> Void

    private var isSelected: Bool { steps != nil }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("自定义")
                        .font(.themeBody.weight(.semibold))
                        .foregroundStyle(Color.themePrimaryText)
                    Text(subtitle)
                        .font(.themeCaption)
                        .foregroundStyle(Color.themeSecondaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "square.and.pencil")
                    .foregroundStyle(isSelected ? Color.themeAccentText : Color.themeSecondaryText)
            }
            .padding(10)
            .background(isSelected ? Color.themeAccent.opacity(0.1) : Color.themeSubtleFill)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.small)
                    .stroke(isSelected ? Color.themeAccent : Color.clear, lineWidth: 2)
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            isSelected
            ? "自定义每日强度，当前 \(Formatters.steps(steps ?? 0)) 步，点击修改"
            : "自定义每日强度，点击输入步数"
        )
    }

    private var subtitle: String {
        guard let steps else {
            return "输入任意步数（\(Formatters.steps(Companion.intensityRange.lowerBound))–\(Formatters.steps(Companion.intensityRange.upperBound))）"
        }
        return "\(Formatters.steps(steps)) 步/天 · 点击修改"
    }
}
