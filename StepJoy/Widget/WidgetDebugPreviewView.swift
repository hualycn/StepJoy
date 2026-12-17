//
//  WidgetDebugPreviewView.swift
//  StepJoy（仅 DEBUG）
//
//  职责：用共享组件视图平铺渲染全部组件形态，便于在模拟器里截图核对视觉。
//       真机上加桌面组件需要手工操作，且不能自动化截图，这个预览页是更可靠的验收手段。
//  依赖：StepJoyWidgetShared 下的组件视图、WidgetPreviewData。
//  被谁使用：RootTabView（`-uiDebugScreen widgetPreview`，仅 DEBUG 编译）。
//

#if DEBUG
import SwiftUI

struct WidgetDebugPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var scheme: ColorScheme = .light
    @State private var hideLockScreenSteps = false

    private let snapshot = WidgetPreviewData.snapshot()

    private var context: WidgetRenderContext {
        WidgetRenderContext(isEvening: false, hideLockScreenSteps: hideLockScreenSteps, weeklyMetric: .steps)
    }

    private var unauthorizedSnapshot: WidgetSnapshot {
        var copy = snapshot
        copy.isAuthorized = false
        return copy
    }

    private var noRouteSnapshot: WidgetSnapshot {
        var copy = snapshot
        copy.journey = nil
        copy.companion = nil
        copy.routeCandidates = []
        return copy
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    toggles
                    if shows("small") { smallSection }
                    if shows("medium") { mediumSection }
                    if shows("chart") { chartSection }
                    if shows("large") { largeSection }
                    if shows("lock") { lockScreenSection }
                    if shows("empty") { emptySection }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.themeBackground)
            .navigationTitle("组件预览（DEBUG）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .tint(Color.themeAccentText)
                }
            }
        }
        .preferredColorScheme(scheme)
    }

    // MARK: - 控制项

    /// 可选的区块过滤：`-uiDebugScreen widgetPreview -widgetPreviewSection chart`
    /// 传了参数就只渲染对应区块（small / medium / chart / large / lock / empty），
    /// 手机上不用滚动就能截图核对单个区块——组件形态多，滚动截图很容易漏掉溢出的那一屏。
    private var sectionFilter: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-widgetPreviewSection"),
              arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    private func shows(_ key: String) -> Bool {
        guard let sectionFilter else { return true }
        return sectionFilter == key
    }

    private var toggles: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("外观", selection: $scheme) {
                Text("浅色").tag(ColorScheme.light)
                Text("深色").tag(ColorScheme.dark)
            }
            .pickerStyle(.segmented)
            Toggle("锁屏隐藏具体步数", isOn: $hideLockScreenSteps)
                .font(.themeBody)
        }
        .padding(14)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.option))
    }

    // MARK: - 各个尺寸

    private var smallSection: some View {
        section("小号 · 158 × 158") {
            VStack(alignment: .leading, spacing: 14) {
                // 两个一行：三个 158 并排在手机宽度上会被裁掉。
                HStack(alignment: .top, spacing: 14) {
                    homeWidget(width: 158, height: 158) {
                        TodayStepsSmallView(snapshot: snapshot, context: context, now: .now)
                    }
                    homeWidget(width: 158, height: 158) {
                        NextStopSmallView(snapshot: snapshot)
                    }
                }
                homeWidget(width: 158, height: 158) {
                    CompanionSmallView(snapshot: snapshot)
                }
            }
        }
    }

    private var mediumSection: some View {
        section("中号 · 338 × 158") {
            VStack(spacing: 14) {
                homeWidget(width: 338, height: 158) {
                    TodayStepsMediumView(snapshot: snapshot, context: context, now: .now)
                }
                homeWidget(width: 338, height: 158) {
                    JourneyMediumView(snapshot: snapshot)
                }
                homeWidget(width: 338, height: 158) {
                    CompanionMediumView(snapshot: snapshot)
                }
            }
        }
    }

    private var chartSection: some View {
        section("图表类 · 中号") {
            VStack(spacing: 14) {
                homeWidget(width: 338, height: 158) {
                    WeeklyMediumView(snapshot: snapshot, context: context) {
                        Text("距离")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(WidgetTheme.accentText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(WidgetTheme.accent.opacity(0.16))
                            .clipShape(Capsule())
                    }
                }
                homeWidget(width: 338, height: 158) {
                    RoutePickerMediumView(snapshot: snapshot, pickerURL: nil)
                }
            }
        }
    }

    private var largeSection: some View {
        section("大号 · 338 × 338") {
            homeWidget(width: 338, height: 338) {
                JourneyLargeView(snapshot: snapshot, now: .now)
            }
        }
    }

    private var lockScreenSection: some View {
        section("锁屏（单色渲染近似）") {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    TodayStepsAccessoryInlineView(snapshot: snapshot, context: context, now: .now)
                    JourneyAccessoryInlineView(snapshot: snapshot)
                    CompanionAccessoryInlineView(snapshot: snapshot)
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        TodayStepsAccessoryRectangularView(snapshot: snapshot, context: context, now: .now)
                        JourneyAccessoryRectangularView(snapshot: snapshot)
                        CompanionAccessoryRectangularView(snapshot: snapshot)
                    }
                    VStack(spacing: 10) {
                        TodayStepsAccessoryCircularView(snapshot: snapshot, context: context, now: .now)
                        CompanionAccessoryCircularView(snapshot: snapshot)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.08, green: 0.10, blue: 0.15), Color(red: 0.16, green: 0.18, blue: 0.24)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .environment(\.colorScheme, .dark)
        }
    }

    private var emptySection: some View {
        section("空态 / 降级") {
            VStack(spacing: 14) {
                homeWidget(width: 338, height: 158) {
                    TodayStepsMediumView(snapshot: unauthorizedSnapshot, context: context, now: .now)
                }
                homeWidget(width: 338, height: 158) {
                    JourneyMediumView(snapshot: noRouteSnapshot)
                }
                homeWidget(width: 338, height: 158) {
                    WidgetNoSnapshotView()
                }
            }
        }
    }

    // MARK: - 版式零件

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.themeSectionTitle)
                .foregroundStyle(Color.themePrimaryText)
            content()
        }
    }

    private func homeWidget<Content: View>(width: CGFloat, height: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(width: width, height: height, alignment: .topLeading)
            .background(WidgetTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
    }
}
#endif
