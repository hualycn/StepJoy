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
    @Relationship(deleteRule: .cascade, inverse: \RouteSegment.node)
    var segments: [RouteSegment]

    init(id: UUID = UUID(), name: String, emoji: String = "📍", nodeDescription: String = "") {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.nodeDescription = nodeDescription
        self.segments = []
    }
}