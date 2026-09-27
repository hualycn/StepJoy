//
//  SettingsView.swift
//  StepJoy
//
//  职责：设置页（每日目标 / 通知 / 数据与隐私 / 关于），全屏展示。
//       通知开关用 @AppStorage 持久化，切换时联动 NotificationScheduler。
//  依赖：AppState、NotificationScheduler。
//  被谁使用：RootTabView、SideMenuListView。
//

import SwiftUI
import UserNotifications

struct SettingsView: View {
    let dailyStepGoal: Int
    /// 今日步数：用于「当天步数太少提醒」开关切换时重排/撤销今天的提醒。
    let todaySteps: Int
    /// 昨天步数：判断用户是否活跃（久未运动提醒只在"看起来不活跃"时排期）。
    let yesterdaySteps: Int?
    /// 当前选中线路名（nil 表示尚未选线）：用于「重置当前线路进度」。
    let currentRouteName: String?
    let onGoalChange: (Int) -> Void
    /// 重置当前线路的用户进度（伙伴位置不受影响）。
    let onResetProgress: () -> Void
    let onDismiss: () -> Void

    @State private var selectedGoal: Int
    @State private var showCustomGoal = false
    @State private var customGoalText = ""
    @State private var showResetProgress = false
    /// 外观主题：与 StepJoyApp 共用同一个 UserDefaults 键，改完立即生效。
    @AppStorage(AppAppearance.storageKey) private var appearanceRawValue = AppAppearance.defaultValue
    /// 系统通知权限被拒时，界面上的开关会"看起来开着但不生效"，需要显式告知用户。
    @State private var notificationPermissionDenied = false

    // 通知开关（@AppStorage 持久化）
    @AppStorage("notifyOvertake") private var notifyOvertake = true
    @AppStorage("notifyNoExercise") private var notifyNoExercise = true
    @AppStorage("notifyEvening") private var notifyEvening = true
    @AppStorage("notifyMorning") private var notifyMorning = false
    @AppStorage("notifyNode") private var notifyNode = false
    @AppStorage("notifyLongTimeNoOpen") private var notifyLongTimeNoOpen = true
    @AppStorage("notifyFinish") private var notifyFinish = true
    @AppStorage("notifyDailyReview") private var notifyDailyReview = false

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
        todaySteps: Int,
        yesterdaySteps: Int?,
        currentRouteName: String?,
        onGoalChange: @escaping (Int) -> Void,
        onResetProgress: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.dailyStepGoal = dailyStepGoal
        self.todaySteps = todaySteps
        self.yesterdaySteps = yesterdaySteps
        self.currentRouteName = currentRouteName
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
                    // 三档并排显示，一眼看全（改成菜单反而多一次点击）。
                    Picker("主题", selection: appearanceSelection) {
                        ForEach(AppAppearance.allCases) { option in
                            Text(option.title).tag(option.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityLabel("主题外观")
                }

                if notificationPermissionDenied {
                    Section {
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
                            Spacer(minLength: 8)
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
                        }
                    }
                }

                // 通知开关按场景分组，避免 8 个开关平铺成一面墙。
                Section("每日提醒") {
                    Toggle("晚间目标提醒 20:00", isOn: Binding(
                        get: { notifyEvening },
                        set: { notifyEvening = $0; rescheduleDailyNotifications() }
                    ))
                    Toggle("早晨唤醒", isOn: Binding(
                        get: { notifyMorning },
                        set: { notifyMorning = $0; rescheduleDailyNotifications() }
                    ))
                    Toggle("每日回顾 22:00", isOn: Binding(
                        get: { notifyDailyReview },
                        set: { notifyDailyReview = $0; rescheduleDailyNotifications() }
                    ))
                }

                Section("伙伴动态") {
                    Toggle("被伙伴超越", isOn: Binding(
                        get: { notifyOvertake },
                        set: { notifyOvertake = $0; updateNotification(type: .companionOvertakes, enabled: $0) }
                    ))
                    Toggle("伙伴到达节点", isOn: Binding(
                        get: { notifyNode },
                        set: { notifyNode = $0; updateNotification(type: .companionReachNode, enabled: $0) }
                    ))
                    Toggle("线路完成", isOn: Binding(
                        get: { notifyFinish },
                        set: { notifyFinish = $0; updateNotification(type: .routeFinish, enabled: $0) }
                    ))
                }

                Section("运动提醒") {
                    // 本地通知读不到健康数据，无法判断"今天是否走过"；
                    // 实际行为是：只在"看起来不活跃"（今天没已知步数、昨天没走过）时排 12:30 的提醒，
                    // 一旦 App 知道今天走过路就撤掉，文案也必须与之保持一致。
                    Toggle("走动提醒 12:30", isOn: Binding(
                        get: { notifyNoExercise },
                        set: { notifyNoExercise = $0; rescheduleNoExerciseReminders() }
                    ))
                    Toggle("久未打开 App", isOn: Binding(
                        get: { notifyLongTimeNoOpen },
                        set: { notifyLongTimeNoOpen = $0 }
                    ))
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
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onDismiss) {
                        Text("完成").fontWeight(.semibold)
                    }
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

    /// 回读系统通知权限：拒绝时要让用户一眼看到"开关不生效"的原因。
    private func refreshNotificationPermission() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationPermissionDenied = settings.authorizationStatus == .denied
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        Task { _ = await UIApplication.shared.open(url) }
    }

    // MARK: - 通知联动

    private func updateNotification(type: NotificationType, enabled: Bool) {
        // 即时/定时通知在触发时按 NotificationType.isEnabled 统一过滤；关闭时移除已排队的请求。
        guard !enabled else { return }
        NotificationScheduler.shared.cancelNotifications(type: type)
    }

    private func rescheduleDailyNotifications() {
        // 重新调度每日定时通知
        NotificationScheduler.shared.scheduleDailyNotifications(dailyStepGoal: selectedGoal)
    }

    private func rescheduleNoExerciseReminders() {
        // 开关变化后重排未来几天的「久未运动」提醒；关闭时会清掉已排期的那些。
        NotificationScheduler.shared.scheduleNoExerciseReminders(
            todaySteps: todaySteps,
            yesterdaySteps: yesterdaySteps
        )
    }
}
