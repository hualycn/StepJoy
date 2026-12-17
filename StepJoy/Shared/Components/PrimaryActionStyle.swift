// 主操作按钮，统一触控高度和禁用状态。
// 依赖应用配色和动态字号。
// 用于引导和表单确认。

import SwiftUI

struct PrimaryActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.themeBody.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(isEnabled ? Color.themeAccentFill : Color.secondary)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
