//
//  CelebrationBanner.swift
//  StepJoy
//
//  职责：抵达节点时的庆祝横幅（扁平，无阴影）。
//  依赖：Theme。
//  被谁使用：MainScreen。
//

import SwiftUI

struct CelebrationBanner: View {
    let nodeName: String

    var body: some View {
        HStack(spacing: 8) {
            Text("🎉 抵达 \(nodeName)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.Colors.accent)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Theme.Colors.accent.opacity(0.12))
        .clipShape(Capsule())
        .padding(.top, 12)
    }
}
