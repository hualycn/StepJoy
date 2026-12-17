//
//  RouteProgress.swift
//  StepJoy
//
//  职责：单条线路独立的累计进度（步数 + 距离）。
//  依赖：SwiftData、Route。
//  被谁使用：SeedDataImporter、ProgressStoring 实现、MainViewModel。
//

import Foundation
import SwiftData

@Model
final class RouteProgress {
    var id: UUID
    var totalSteps: Int
    var totalDistance: Double
    var updatedAt: Date
    var route: Route

    init(id: UUID = UUID(), totalSteps: Int = 0, totalDistance: Double = 0, updatedAt: Date = .now, route: Route) {
        self.id = id
        self.totalSteps = totalSteps
        self.totalDistance = totalDistance
        self.updatedAt = updatedAt
        self.route = route
    }
}