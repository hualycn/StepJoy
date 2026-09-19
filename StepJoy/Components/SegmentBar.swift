//
//  SegmentBar.swift
//  StepJoy
//
//  职责：展示当前路段进度的横向进度条。
//  依赖：Theme。
//  被谁使用：MainScreen。
//

import SwiftUI

struct SegmentBar: View {
    let percent: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.Colors.track)
                Capsule()
                    .fill(Theme.Colors.accent)
                    .frame(width: geometry.size.width * max(0, min(percent, 100)) / 100)
                    .animation(.easeOut(duration: 0.8), value: percent)
            }
        }
        .frame(height: 10)
    }
}