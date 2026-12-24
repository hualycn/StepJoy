//
//  AppState.swift
//  StepJoy
//
//  职责：应用全局状态（首次安装日期 + 当前选中线路 + 全局同步游标/锚点 + 当前伙伴 + 每日步数目标），唯一一条记录。
//  依赖：SwiftData、Route。
//  被谁使用：SeedDataImporter、ProgressStoring 实现、MainViewModel。
//

import Foundation
import SwiftData

@Model
final class AppState {
    @Attribute(.unique) var key: String = "app"
    var installDate: Date
    var currentRoute: Route?
    var lastSyncAt: Date?
    var stepAnchor: Data?
    var distanceAnchor: Data?
    var currentCompanion: Companion?
    var dailyStepGoal: Int
    var hasCompletedOnboarding: Bool
    var planDay: String?
    var planGoal: Int?
    var firstCompanionAt: Date?

    func effectiveGoal(on date: Date = .now) -> Int {
        if planDay == TravelEntry.dayString(date), let planGoal { return planGoal }
        return dailyStepGoal
    }

    init(
        installDate: Date = .now,
        currentRoute: Route? = nil,
        lastSyncAt: Date? = nil,
        stepAnchor: Data? = nil,
        distanceAnchor: Data? = nil,
        currentCompanion: Companion? = nil,
        dailyStepGoal: Int = 6000,
        hasCompletedOnboarding: Bool = false
    ) {
        self.installDate = installDate
        self.currentRoute = currentRoute
        self.lastSyncAt = lastSyncAt
        self.stepAnchor = stepAnchor
        self.distanceAnchor = distanceAnchor
        self.currentCompanion = currentCompanion
        self.dailyStepGoal = dailyStepGoal
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }
}
