// 应用数据模型和存储路径的唯一入口。
// 依赖 SwiftData，数据库存放在应用私有目录，扩展仅访问汇总快照。
// 应用启动、预览和测试使用同一套模型。

import Foundation
import SwiftData

enum AppDatabase {
    static let schema = Schema([
        RouteNode.self, Route.self, RouteSegment.self, RouteProgress.self, AppState.self,
        Companion.self, CompanionRouteProgress.self, OvertakeEvent.self, CompanionDiary.self,
        DailyStepRecord.self, SeedMetadata.self, RouteSelectionPeriod.self, RouteDayCredit.self,
        TravelEntry.self, JournalStart.self, JournalDistance.self,
        TravelProfile.self, TravelDay.self, TravelLetter.self,
    ], version: Schema.Version(2, 1, 1))

    static func make(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let config: ModelConfiguration
        if inMemory {
            config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        } else {
            let location = try url ?? FileManager.default
                .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                .appending(path: "StepJoy.store")
            config = ModelConfiguration(schema: schema, url: location, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, configurations: [config])
    }
}
