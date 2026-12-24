import Combine
import SwiftUI

/// 只在风景详情覆盖少量透明图形，底下的风景沿用预绘原图。
struct LandscapeMotion: View {
    let place: String
    let light: Daylight
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var enabled = false

    private func updatePower() {
        let p = ProcessInfo.processInfo
        enabled = !p.isLowPowerModeEnabled && p.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
    }

    var body: some View {
        Color.clear.overlay {
            if enabled && !reduce && phase == .active {
                let theme = TravelPlace.named(place).theme
                TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { tick in
                    let time = tick.date.timeIntervalSinceReferenceDate
                    Canvas { ctx, size in
                        let w = size.width
                        let h = size.height
                        if light == .night {
                            for i in 1...16 {
                                let x = w * Double(i * 61 % 97) / 100
                                let y = h * Double(i * 17 % 23 + 2) / 100
                                let pulse = 0.5 + 0.5 * sin(time * 1.4 + Double(i) * 2.8)
                                let r = 1.0 + pulse * 2
                                var p = Path()
                                p.move(to: CGPoint(x: x - r, y: y))
                                p.addLine(to: CGPoint(x: x + r, y: y))
                                p.move(to: CGPoint(x: x, y: y - r))
                                p.addLine(to: CGPoint(x: x, y: y + r))
                                ctx.stroke(p, with: .color(.white.opacity(pulse * 0.88)), lineWidth: 1)
                            }
                        } else {
                            for i in 0..<3 {
                                let f = Double(i)
                                let x = (time * (3.5 + f) + 155 * f).truncatingRemainder(dividingBy: w + 130) - 65
                                let y = h * (0.075 + f * 0.045)
                                var p = Path()
                                p.addEllipse(in: CGRect(x: x - 50, y: y, width: 94, height: 4))
                                p.addEllipse(in: CGRect(x: x - 22, y: y - 5, width: 36, height: 9))
                                p.addEllipse(in: CGRect(x: x + 3, y: y - 2, width: 27, height: 6))
                                ctx.fill(p, with: .color(.white.opacity(0.32)))
                            }
                        }
                        if [.lake, .river, .coast, .village].contains(theme) {
                            for i in 0..<18 {
                                let f = Double(i)
                                let x = w * (0.18 + Double(i * 37 % 60) / 100) + 5 * sin(time + f)
                                let y = h * (0.63 + Double(i * 7 % 12) / 100)
                                let wave = 0.5 + 0.5 * cos(time * 1.8 + f)
                                var p = Path()
                                p.move(to: CGPoint(x: x, y: y))
                                p.addQuadCurve(
                                    to: CGPoint(x: x + 8 + wave * 14, y: y),
                                    control: CGPoint(x: x + 6, y: y + wave * 2))
                                ctx.stroke(p, with: .color(.white.opacity(0.58 * wave)), lineWidth: 1)
                            }
                        }
                    }
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
            .onAppear { updatePower() }.onDisappear { enabled = false }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
                updatePower()
            }
            .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) {
                _ in updatePower()
            }
    }
}
