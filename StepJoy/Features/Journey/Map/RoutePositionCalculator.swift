//
//  RoutePositionCalculator.swift
//  StepJoy
//
//  职责：虚拟位置计算——把线路里程（distanceFromStart）映射到节点折线上的经纬度坐标。
//       纯函数，无 UI 依赖，便于单元测试。
//  依赖：无。
//  被谁使用：MainViewModel（派生虚拟位置）、地图组件（展示）。
//
//  口径：以 SeedData 的 distanceFromStart 为权威里程（与 ProgressCalculator 完全同源），
//        坐标只负责决定"里程落在地图上的哪个位置"，保证进度环、时间线、地图三处一致。
//

import Foundation

struct RoutePositionCalculator {

    /// 由"节点坐标 + 节点里程 + 当前里程"插值出虚拟位置。
    /// - Parameters:
    ///   - coordinates: 与 nodeDistances 对齐的 (纬度, 经度) 数组；节点缺少坐标则返回 nil
    ///   - nodeDistances: 每个节点距起点的里程（单调递增，末项为线路总长）
    ///   - distance: 当前已完成里程（会被钳制到 [0, 总长]）
    /// - Returns: 虚拟位置坐标；节点不足、无坐标或总长非法时返回 nil
    static func position(
        coordinates: [(latitude: Double?, longitude: Double?)],
        nodeDistances: [Double],
        distance: Double
    ) -> (latitude: Double, longitude: Double)? {
        guard nodeDistances.count == coordinates.count, nodeDistances.count > 0 else { return nil }
        guard let first = coordinates.first, let lat0 = first.latitude, let lon0 = first.longitude else { return nil }

        // 只有一个节点：无论进度如何都返回该点。
        // 必须放在总长校验之前：单节点线路的总长为 0，先校验总长会把它误判成"无坐标线路"。
        if nodeDistances.count == 1 { return (lat0, lon0) }

        let total = nodeDistances[nodeDistances.count - 1]
        guard total > 0 else { return nil }
        let clamped = min(max(distance, 0), total)

        // 定位当前里程所在的段 [index, index+1]。
        var index = 0
        while index < nodeDistances.count - 2, nodeDistances[index + 1] < clamped {
            index += 1
        }

        let d0 = nodeDistances[index]
        let d1 = nodeDistances[index + 1]
        guard let latA = coordinates[index].latitude, let lonA = coordinates[index].longitude,
              let latB = coordinates[index + 1].latitude, let lonB = coordinates[index + 1].longitude else {
            return nil
        }

        let span = d1 - d0
        let t = span > 0 ? (clamped - d0) / span : 0
        return (
            latitude: latA + (latB - latA) * t,
            longitude: lonA + (lonB - lonA) * t
        )
    }
}
