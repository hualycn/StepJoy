// 手动设置伙伴位置，使用系统滑块及固定底部确认按钮。
// 依赖 SwiftUI 和当前页面的展示数据。
// 由上层页面提供数据与操作。

import SwiftUI

struct CompanionPositionSheet: View {
    let route: Route
    let userDistance: Double
    let onConfirm: (Double) -> Void
    let onCancel: () -> Void

    @State private var adjustedDistance: Double
    @State private var selectedPreset: PositionPreset? = nil
    /// 预设被点击时落到的里程：用于判断预设是否仍然生效（拖动后自动失效）。
    @State private var appliedPresetDistance: Double? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    enum PositionPreset: String, CaseIterable {
        case backToStart
        case alignWithUser
        case nextNode

        var title: String {
            switch self {
            case .backToStart: return "回到起点"
            case .alignWithUser: return "和我平齐"
            case .nextNode: return "前进到下一站"
            }
        }

        var icon: String {
            switch self {
            case .backToStart: return "arrow.uturn.backward"
            case .alignWithUser: return "person.fill"
            case .nextNode: return "arrow.right.circle"
            }
        }
    }

    init(
        route: Route,
        currentDistance: Double,
        userDistance: Double,
        onConfirm: @escaping (Double) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.route = route
        self.userDistance = userDistance
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        _adjustedDistance = State(initialValue: min(max(0, currentDistance), max(0, route.totalDistance)))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // 当前位置
                    VStack(alignment: .leading, spacing: 8) {
                        Text("当前位置")
                            .font(.themeSectionTitle)
                        let distances = typeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                            : AnyLayout(HStackLayout())
                        distances {
                            Text("\(Formatters.kilometers(adjustedDistance)) km")
                                .font(.themeMetricLarge)
                                .foregroundStyle(Color.themeCompanionMarker)
                                .monospacedDigit()
                            Text("/ \(Formatters.kilometers(route.totalDistance)) km")
                                .font(.themeBody)
                                .foregroundStyle(.secondary)
                        }
                        // 进度条
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                ProgressTrack(
                                    progress: progressRatio,
                                    height: 8,
                                    fill: Color.themeCompanionMarker
                                )
                                // 用户位置标记：与首页对比卡保持同一套语义（你=深橙，伙伴=浅橙）
                                Circle()
                                    .fill(Color.themeAccentText)
                                    .frame(width: 12, height: 12)
                                    .overlay(Circle().stroke(Color.white, lineWidth: 2))
                                    .offset(x: geo.size.width * userRatio - 6)
                            }
                        }
                        .frame(height: 12)
                        HStack {
                            HStack(spacing: 4) {
                                Image(systemName: "pawprint.fill").font(.system(size: 10, weight: .bold))
                                Text("伙伴")
                            }
                            .foregroundStyle(Color.themeCompanionMarker)
                            Spacer()
                            HStack(spacing: 4) {
                                Image(systemName: "person.fill").font(.system(size: 10, weight: .bold))
                                Text("你的位置")
                            }
                            .foregroundStyle(Color.themeAccentText)
                        }
                        .font(.themeCaption)
                    }

                    // 快捷预设
                    VStack(alignment: .leading, spacing: 12) {
                        Text("快捷设置")
                            .font(.themeSectionTitle)
                        VStack(spacing: 8) {
                            ForEach(PositionPreset.allCases, id: \.self) { preset in
                                let isActive = isPresetActive(preset)
                                Button {
                                    let target = presetDistance(for: preset)
                                    selectedPreset = preset
                                    appliedPresetDistance = target
                                    adjustedDistance = target
                                } label: {
                                    HStack {
                                        Image(systemName: preset.icon)
                                            .foregroundStyle(Color.themeAccentText)
                                            .frame(width: 24)
                                        Text(preset.title)
                                            .font(.themeBody)
                                        Spacer()
                                        if isActive {
                                            Image(systemName: "checkmark")
                                                .foregroundStyle(Color.themeAccentText)
                                        }
                                    }
                                    .padding(12)
                                    .background(isActive ? Color.themeAccent.opacity(0.1) : Color.themeSubtleFill)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // 滑块微调
                    VStack(alignment: .leading, spacing: 12) {
                        Text("微调位置")
                            .font(.themeSectionTitle)

                        HStack {
                            Button("后退 100 米", systemImage: "minus.circle") { move(by: -1) }
                                .disabled(adjustedDistance <= 0)
                            // iOS 27 会为离散滑块的每一档创建视图，川藏线就有 21,400 档。
                            // 只在拖动时按百米取整，让快捷设置保留精确的站点和用户位置。
                            Slider(value: sliderProgress) {
                                Text("微调伙伴位置")
                            }
                            .accessibilityValue("\(Formatters.kilometers(adjustedDistance)) 公里")
                            .accessibilityAdjustableAction { direction in
                                switch direction {
                                case .increment: move(by: 1)
                                case .decrement: move(by: -1)
                                @unknown default: break
                                }
                            }
                            Button("前进 100 米", systemImage: "plus.circle") { move(by: 1) }
                                .disabled(adjustedDistance >= route.totalDistance)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .font(.title2)
                        .tint(Color.themeAccentText)

                        HStack {
                            Text("0 km")
                            Spacer()
                            Text("全程 \(Formatters.kilometersRounded(route.totalDistance)) km")
                        }
                        .font(.themeCaption)
                        .foregroundStyle(Color.themeSecondaryText)
                        .monospacedDigit()
                        .accessibilityHidden(true)
                    }

                }
                .padding(20)
                .frame(maxWidth: 580)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) {
                Button("确认调整") { onConfirm(adjustedDistance) }
                    .buttonStyle(PrimaryActionStyle())
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .frame(maxWidth: 580)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
            }
            .navigationTitle("调整伙伴位置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onCancel) { Label("取消", systemImage: "xmark") }
                        .accessibilityLabel("取消")
                }
            }
        }
    }

    private static let stepMeters = 100.0

    static func sliderDistance(fraction: Double, total: Double) -> Double {
        guard total > 0, fraction > 0 else { return 0 }
        guard fraction < 1 else { return total }
        return min((fraction * total / stepMeters).rounded() * stepMeters, total)
    }

    private var sliderProgress: Binding<Double> {
        Binding(get: { progressRatio }, set: { fraction in
            adjustedDistance = Self.sliderDistance(fraction: fraction, total: route.totalDistance)
        })
    }

    private func move(by steps: Double) {
        adjustedDistance = max(0, min(adjustedDistance + steps * Self.stepMeters, route.totalDistance))
    }

    private var progressRatio: Double {
        guard route.totalDistance > 0 else { return 0 }
        return min(max(adjustedDistance / route.totalDistance, 0), 1)
    }

    private var userRatio: Double {
        guard route.totalDistance > 0 else { return 0 }
        return min(max(userDistance / route.totalDistance, 0), 1)
    }

    /// 各节点里程（按 order 升序），用于「前进到下一站」。
    private var nodeDistances: [Double] {
        route.segments
            .sorted { $0.order < $1.order }
            .map(\.distanceFromStart)
    }

    private func presetDistance(for preset: PositionPreset) -> Double {
        switch preset {
        case .backToStart:
            return 0
        case .alignWithUser:
            return max(0, min(userDistance, route.totalDistance))
        case .nextNode:
            // 以当前滑块位置为基准，取下一个尚未到达的节点；已在终点时保持终点。
            return nodeDistances.first { $0 > adjustedDistance + 0.5 } ?? route.totalDistance
        }
    }

    /// 预设是否仍然生效：点过该预设、且当前里程仍是它落到的那一档（手动拖动后自动失效）。
    private func isPresetActive(_ preset: PositionPreset) -> Bool {
        guard selectedPreset == preset, let appliedPresetDistance else { return false }
        return abs(appliedPresetDistance - adjustedDistance) < 1
    }
}
