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
    let onGoalChange: (Int) -> Void
    let onDismiss: () -> Void

    @State private var selectedGoal: Int
    @State private var showCustomGoal = false
    @State private var customGoalText = ""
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

    /// 从 Info.plist 读取版本号，读取失败时回退 "1.0.0"。
    private static let appVersion: String = {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }()

    init(dailyStepGoal: Int, onGoalChange: @escaping (Int) -> Void, onDismiss: @escaping () -> Void) {
        self.dailyStepGoal = dailyStepGoal
        self.onGoalChange = onGoalChange
        self.onDismiss = onDismiss
        _selectedGoal = State(initialValue: dailyStepGoal)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("每日运动目标") {
                    ForEach(goalOptions, id: \.self) { goal in
                        Button(action: {
                            selectedGoal = goal
                            onGoalChange(goal)
                        }) {
                            HStack {
                                Text("\(goal) 步")
                                    // Button 标签默认取强调色（系统蓝），目标列表必须显式用主文字色。
                                    .foregroundStyle(Color.themePrimaryText)
                                Spacer()
                                if selectedGoal == goal {
                                    Image(systemName: "checkmark").foregroundStyle(Color.themeAccentText)
                                }
                            }
                        }
                    }
                    Button(action: { showCustomGoal = true }) {
                        HStack {
                            Text("自定义")
                                .foregroundStyle(Color.themePrimaryText)
                            Spacer()
                            if !goalOptions.contains(selectedGoal) {
                                // Button 标签里的 .secondary 会解析成半透明强调色（发蓝），这里显式取主题次要文字色。
                                Text("\(selectedGoal) 步").foregroundStyle(Color.themeSecondaryText)
                                Image(systemName: "checkmark").foregroundStyle(Color.themeAccentText)
                            }
                        }
                    }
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
                                    .background(Color.themeAccentText)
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
                    Toggle("当天步数太少提醒", isOn: Binding(
                        get: { notifyNoExercise },
                        set: { notifyNoExercise = $0 }
                    ))
                    Toggle("久未打开 App", isOn: Binding(
                        get: { notifyLongTimeNoOpen },
                        set: { notifyLongTimeNoOpen = $0 }
                    ))
                }

                Section("数据与隐私") {
                    NavigationLink {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("所有数据仅存储在本地，不上传服务器。")
                            Text("App 不读取定位信息，地图仅展示公开线路坐标。")
                            Text("健康数据通过 HealthKit 读取，仅用于步数统计。")
                        }
                        .font(.themeBody)
                        .foregroundStyle(.secondary)
                        .padding()
                        .navigationTitle("数据与隐私")
                        Spacer()
                    } label: {
                        Label("数据与隐私", systemImage: "lock.shield")
                            .foregroundStyle(.primary)
                    }
                }

                Section("关于") {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text(Self.appVersion).foregroundStyle(.secondary)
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
                    if let goal = Int(customGoalText), goal > 0 {
                        selectedGoal = goal
                        onGoalChange(goal)
                    }
                }
            } message: {
                Text("请输入每日步数目标")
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
}
