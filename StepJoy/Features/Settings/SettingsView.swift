//
//  SettingsView.swift
//  StepJoy
//
//  职责：设置页（每日目标、外观、提醒、重置和应用信息）。
//       通知开关用 @AppStorage 持久化，切换时联动 NotificationScheduler。
//  依赖：AppState、NotificationScheduler。
//  被谁使用：RootTabView、SideMenuListView。
//

import SwiftUI
import UserNotifications

struct SettingsView: View {
    let dailyStepGoal: Int
    /// 当前选中线路名（nil 表示尚未选线）：用于「重置当前线路进度」。
    let currentRouteName: String?
    let onRemindersChange: () -> Void
    let onGoalChange: (Int) -> Void
    /// 重置当前线路的用户进度（伙伴位置不受影响）。
    let onResetProgress: () -> Void
    let onDismiss: () -> Void

    @State private var selectedGoal: Int
    @State private var showCustomGoal = false
    @State private var customGoalText = ""
    @State private var showResetProgress = false
    @Environment(\.dynamicTypeSize) private var typeSize
    /// 外观主题：与 StepJoyApp 共用同一个 UserDefaults 键，改完立即生效。
    @AppStorage(AppAppearance.storageKey) private var appearanceRawValue = AppAppearance.defaultValue
    /// 系统通知权限被拒时，界面上的开关会"看起来开着但不生效"，需要显式告知用户。
    @State private var notificationPermissionDenied = false

    private let goalOptions = [3000, 5000, 6000, 8000, 10000, 15000]

    /// 菜单选择器的绑定：选中即落库（经 onGoalChange 写回 AppState 并重排晚间提醒）。
    private var goalSelection: Binding<Int> {
        Binding(
            get: { selectedGoal },
            set: { goal in
                selectedGoal = goal
                onGoalChange(goal)
            }
        )
    }

    /// 外观选择绑定：直接写 UserDefaults，由 `.appAppearance()` 施加到窗口与各弹层。
    /// 本页自身也贴了 `.appAppearance()`（见 RootTabView），所以改完当场就能看到效果。
    private var appearanceSelection: Binding<String> {
        Binding(
            get: { appearanceRawValue },
            set: { appearanceRawValue = $0 }
        )
    }

    init(
        dailyStepGoal: Int,
        currentRouteName: String?,
        onRemindersChange: @escaping () -> Void,
        onGoalChange: @escaping (Int) -> Void,
        onResetProgress: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.dailyStepGoal = dailyStepGoal
        self.currentRouteName = currentRouteName
        self.onRemindersChange = onRemindersChange
        self.onGoalChange = onGoalChange
        self.onResetProgress = onResetProgress
        self.onDismiss = onDismiss
        _selectedGoal = State(initialValue: dailyStepGoal)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    // 档位用菜单选择：一行搞定，不再把 6 个档位平铺成 6 行把下面的设置挤走。
                    Picker("每日目标", selection: goalSelection) {
                        ForEach(goalOptions, id: \.self) { goal in
                            Text("\(Formatters.steps(goal)) 步").tag(goal)
                        }
                        // 当前值不在档位里（用户自定义过）时补一项，保证选中值能正常回显。
                        if !goalOptions.contains(selectedGoal) {
                            Text("\(Formatters.steps(selectedGoal)) 步").tag(selectedGoal)
                        }
                    }
                    .pickerStyle(.menu)

                    Button {
                        // 回填当前值，方便在现有目标上微调，而不是从空白开始输入。
                        customGoalText = String(selectedGoal)
                        showCustomGoal = true
                    } label: {
                        // Button 标签默认取强调色（系统蓝），这里显式用主文字色。
                        Text("自定义目标…")
                            .foregroundStyle(Color.themePrimaryText)
                    }
                } footer: {
                    Text("可选 \(Formatters.steps(StepGoalInput.range.lowerBound)) – \(Formatters.steps(StepGoalInput.range.upperBound)) 步；也可以直接输入任意数值。")
                }

                Section("外观") {
                    if typeSize.isAccessibilitySize {
                        appearancePicker.pickerStyle(.menu)
                    } else {
                        appearancePicker.pickerStyle(.segmented)
                    }
                }

                if notificationPermissionDenied {
                    Section {
                        let layout = typeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                        layout {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: "bell.slash")
                                    .font(.system(size: 20))
                                    .foregroundStyle(Color.themeAccentText)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("系统通知已关闭")
                                        .font(.themeBody.weight(.semibold))
                                    Text("下面的提醒开关已开启也不会响，请到系统设置里允许「步里」发送通知。")
                                        .font(.themeFootnote)
                                        .foregroundStyle(Color.themeSecondaryText)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Button {
                                openSystemSettings()
                            } label: {
                                Text("去设置")
                                    .font(.themeFootnote.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.themeAccentFill)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }

                // 通知开关按场景分组，避免 8 个开关平铺成一面墙。
                Section("每日提醒") {
                    ReminderToggle("晚间目标提醒 20:00", type: .eveningGoal, onChange: onRemindersChange)
                    ReminderToggle("早晨唤醒", type: .morningWakeup, onChange: onRemindersChange)
                    ReminderToggle("每日回顾 22:00", type: .dailyReview, onChange: onRemindersChange)
                }

                Section("伙伴动态") {
                    ReminderToggle("被伙伴超越", type: .companionOvertakes, onChange: onRemindersChange)
                    ReminderToggle("伙伴到达节点", type: .companionReachNode, onChange: onRemindersChange)
                    ReminderToggle("线路完成", type: .routeFinish, onChange: onRemindersChange)
                }

                Section("运动提醒") {
                    // 本地通知读不到健康数据，无法判断"今天是否走过"；
                    // 实际行为是：只在"看起来不活跃"（今天没已知步数、昨天没走过）时排 12:30 的提醒，
                    // 一旦 App 知道今天走过路就撤掉，文案也必须与之保持一致。
                    ReminderToggle("走动提醒 12:30", type: .longNoExercise, onChange: onRemindersChange)
                    ReminderToggle("久未打开 App", type: .longTimeNoOpen, onChange: onRemindersChange)
                }

                Section {
                    Button(role: .destructive) {
                        showResetProgress = true
                    } label: {
                        Text("重置当前线路进度")
                    }
                    .disabled(currentRouteName == nil)
                } header: {
                    Text("进度")
                } footer: {
                    if let currentRouteName {
                        Text("把「\(currentRouteName)」的累计里程与步数清零，重新从起点走；伙伴在这条线路上的位置不受影响。")
                    } else {
                        Text("还没有选择线路，先在线路页选一条吧。")
                    }
                }

                Section("数据与隐私") {
                    NavigationLink {
                        ScrollView {
                            PrivacyContent()
                                .padding(20)
                                .frame(maxWidth: 620)
                                .frame(maxWidth: .infinity)
                        }
                        .background(Color.themeBackground)
                        .navigationTitle("数据与隐私")
                    } label: {
                        Label("数据与隐私", systemImage: "lock.shield")
                            .foregroundStyle(.primary)
                    }
                }

                Section("关于") {
                    HStack {
                        Text("版本")
                        Spacer()
                        // 与菜单「关于」页共用 AppInfo.version，避免两处版本号格式不一致。
                        Text(AppInfo.version).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .pagePinnedAction) {
                    Button(action: onDismiss) {
                        Label("完成", systemImage: "checkmark")
                    }
                    .accessibilityLabel("完成")
                    .tint(Color.themeAccentText)
                }
            }
            .tint(Color.themeAccent)
            .alert("自定义目标", isPresented: $showCustomGoal) {
                TextField("输入步数", text: $customGoalText).keyboardType(.numberPad)
                Button("取消", role: .cancel) { }
                Button("确定") {
                    if let goal = StepGoalInput.normalized(from: customGoalText) {
                        selectedGoal = goal
                        onGoalChange(goal)
                    }
                }
            } message: {
                Text("请输入 \(StepGoalInput.range.lowerBound) – \(StepGoalInput.range.upperBound) 之间的每日步数目标")
            }
            .alert("重置当前线路进度", isPresented: $showResetProgress) {
                Button("取消", role: .cancel) { }
                Button("重置", role: .destructive) { onResetProgress() }
            } message: {
                Text("「\(currentRouteName ?? "")」的累计里程与步数会清零，重新从起点开始。此操作无法撤销。")
            }
            .task { await refreshNotificationPermission() }
        }
    }

    private var appearancePicker: some View {
        Picker("主题", selection: appearanceSelection) {
            ForEach(AppAppearance.allCases) { option in
                Text(option.title).tag(option.rawValue)
            }
        }
        .accessibilityLabel("主题外观")
    }

    /// 回读系统通知权限：拒绝时要让用户一眼看到"开关不生效"的原因。
    private func refreshNotificationPermission() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationPermissionDenied = settings.authorizationStatus == .denied
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        Task { _ = await UIApplication.shared.open(url) }
    }
}

private struct ReminderToggle: View {
    let title: String
    let onChange: () -> Void
    @AppStorage private var enabled: Bool

    init(_ title: String, type: NotificationType, onChange: @escaping () -> Void) {
        self.title = title
        self.onChange = onChange
        _enabled = AppStorage(wrappedValue: type.defaultEnabled, type.settingsKey)
    }

    var body: some View {
        Toggle(title, isOn: $enabled)
            .onChange(of: enabled) { _, _ in onChange() }
    }
}
