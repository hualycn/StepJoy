//
//  ProgressCalculator.swift
//  StepJoy
//
//  职责：线路进度计算的纯函数实现（整体百分比、当前段、段内进度、剩余距离）。
//  依赖：RouteProgressResult。
//  被谁使用：MainViewModel；单元测试直接覆盖。
//

import Foundation

struct ProgressCalculator: ProgressCalculating {

    func calculate(distance: Double, nodeDistances: [Double]) -> RouteProgressResult {
        guard let total = nodeDistances.last, total > 0 else {
            return .zero
        }

        let clampedDistance = min(max(distance, 0), total)
        let overallPercent = clampedDistance / total * 100

        var nextIndex: Int?
        for (index, nodeDistance) in nodeDistances.enumerated() where nodeDistance > distance {
            nextIndex = index
            break
        }

        let lastIndex = nodeDistances.count - 1
        let prevIndex: Int
        if let next = nextIndex {
            prevIndex = max(next - 1, 0)
        } else {
            prevIndex = lastIndex
        }

        var segmentPercent = 100.0
        var remaining = 0.0
        if let next = nextIndex {
            let prevDistance = nodeDistances[prevIndex]
            let nextDistance = nodeDistances[next]
            let segmentLength = nextDistance - prevDistance
            if segmentLength > 0 {
                segmentPercent = min(max((distance - prevDistance) / segmentLength * 100, 0), 100)
            }
            remaining = max(nextDistance - distance, 0)
        }

        return RouteProgressResult(
            overallPercent: min(overallPercent, 100),
            prevIndex: prevIndex,
            nextIndex: nextIndex,
            segmentPercent: segmentPercent,
            remaining: remaining
        )
    }
}