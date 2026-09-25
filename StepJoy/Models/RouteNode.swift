//
//  RouteNode.swift
//  StepJoy
//
//  职责：全局节点库，供多条线路通过 RouteSegment 复用。
//  依赖：SwiftData。
//  被谁使用：RouteSegment、SeedDataImporter、MainViewModel（展示）。
//

import Foundation
import SwiftData

@Model
final class RouteNode {
    var id: UUID
    var name: String
    var emoji: String
    var nodeDescription: String
    /// 节点经纬度（GCJ-02，火星坐标系，与苹果地图/高德底图一致）。可选：部分旧数据或 Mock 数据可能没有坐标。
    /// 地图展示与虚拟位置插值依赖这两个字段；未提供坐标时地图卡降级为占位提示。
    var latitude: Double?
    var longitude: Double?
    @Relationship(deleteRule: .cascade, inverse: \RouteSegment.node)
    var segments: [RouteSegment]

    init(
        id: UUID = UUID(),
        name: String,
        emoji: String = "📍",
        nodeDescription: String = "",
        latitude: Double? = nil,
        longitude: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.nodeDescription = nodeDescription
        self.latitude = latitude
        self.longitude = longitude
        self.segments = []
    }
}