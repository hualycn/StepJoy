//
//  CompanionPositionSheet.swift
//  StepJoy
//
//  职责：伙伴位置手动设置页（回到起点/和我平齐/前进到节点/拖动微调）。
//  依赖：CompanionRouteProgress、Route。
//  被谁使用：伙伴 Tab、设置页。
//
//  说明：微调滑块为自绘的 PositionSlider（单条轨道），不使用系统 Slider：
//       系统 Slider 在「label + minimumValueLabel + maximumValueLabel」组合下会额外渲染一行元素，
//       视觉上像多出一条线，且与 App 自身进度条风格不一致。
//

import SwiftUI

struct CompanionPositionSheet: View {
    let route: Route
    let currentDistance: Double
    let userDistance: Double
    let onConfirm: (Double) -> Void
    let onCancel: () -> Void

    @State private var adjustedDistance: Double
    @State private var selectedPreset: PositionPreset? = nil
    /// 预设被点击时落到的里程：用于判断预设是否仍然生效（拖动后自动失效）。
    @State private var appliedPresetDistance: Double? = nil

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
        self.currentDistance = currentDistance
        self.userDistance = userDistance
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        _adjustedDistance = State(initialValue: currentDistance)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // 当前位置
                    VStack(alignment: .leading, spacing: 8) {
                        Text("当前位置")
                            .font(.themeSectionTitle)
                        HStack {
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
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.gray.opacity(0.15))
                                    .frame(height: 8)
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.themeCompanionMarker)
                                    .frame(width: geo.size.width * progressRatio, height: 8)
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
                                    .background(isActive ? Color.themeAccent.opacity(0.1) : Color.gray.opacity(0.05))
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

                        // 自绘单轨滑块：只有一条轨道 + 一个圆点手柄。
                        PositionSlider(
                            value: $adjustedDistance,
                            range: 0...max(route.totalDistance, 1),
                            step: 100
                        )
                        // 预设高亮由 isPresetActive 按"里程是否仍等于该预设落点"判定，
                        // 这里不再用 onChange 清空 selectedPreset——那样刚点完预设就会被清掉。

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

                    Spacer(minLength: 20)

                    // 确认按钮
                    Button {
                        onConfirm(adjustedDistance)
                    } label: {
                        Text("确认调整")
                            .font(.themeBody.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.themeAccentText)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
                    }
                }
                .padding(20)
            }
            .navigationTitle("调整伙伴位置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { onCancel() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("确认") { onConfirm(adjustedDistance) }
                        .fontWeight(.semibold)
                        .tint(Color.themeAccentText)
                }
            }
        }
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
            return userDistance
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

/// 位置微调滑块：自绘单条轨道 + 圆形手柄，避免系统 Slider 多渲染一行元素。
/// 视觉沿用 App 的进度条语言（胶囊轨道 + 白底描边圆点）。
private struct PositionSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    private let trackHeight: CGFloat = 8
    private let thumbSize: CGFloat = 28

    private var fraction: Double {
        let span = max(range.upperBound - range.lowerBound, 1)
        return min(max((value - range.lowerBound) / span, 0), 1)
    }

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.themeTrack)
                    .frame(height: trackHeight)

                Capsule()
                    .fill(Color.themeCompanionMarker)
                    .frame(width: CGFloat(fraction) * width, height: trackHeight)

                Circle()
                    .fill(Color.themeCard)
                    .frame(width: thumbSize, height: thumbSize)
                    .overlay(Circle().stroke(Color.themeCompanionMarker, lineWidth: 3))
                    .shadow(color: .black.opacity(0.15), radius: 4, x: 0, y: 2)
                    .offset(x: CGFloat(fraction) * width - thumbSize / 2)
            }
            .frame(maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        update(to: gesture.location.x, width: width)
                    }
            )
        }
        .frame(height: thumbSize + 4)
        .accessibilityElement()
        .accessibilityLabel("微调伙伴位置")
        .accessibilityValue("\(Formatters.kilometers(value)) 公里")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                update(to: fraction + step * 10 / max(range.upperBound - range.lowerBound, 1))
            case .decrement:
                update(to: fraction - step * 10 / max(range.upperBound - range.lowerBound, 1))
            @unknown default:
                break
            }
        }
    }

    /// 按宽度比例更新（0~1 的比例）
    private func update(to ratio: Double) {
        value = clamped(range.lowerBound + ratio * (range.upperBound - range.lowerBound))
    }

    /// 按屏幕坐标更新（x 像素）
    private func update(to x: CGFloat, width: CGFloat) {
        update(to: Double(x / width))
    }

    /// 吸附到 step 并对齐到取值范围内
    private func clamped(_ raw: Double) -> Double {
        let stepped = step > 0 ? (raw / step).rounded() * step : raw
        return min(max(stepped, range.lowerBound), range.upperBound)
    }
}
