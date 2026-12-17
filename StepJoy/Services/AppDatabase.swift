// 应用数据模型和存储路径的唯一入口。
// 依赖 SwiftData，兼容旧版私有目录和扩展共享目录。
// 应用启动、预览和测试使用同一套模型。

import Foundation
import SwiftData

enum AppDatabase {
    static let schema = Schema([
        RouteNode.self, Route.self, RouteSegment.self, RouteProgress.self, AppState.self,
        Companion.self, CompanionRouteProgress.self, OvertakeEvent.self, CompanionDiary.self,
        DailyStepRecord.self, SeedMetadata.self, RouteSelectionPeriod.self, RouteDayCredit.self,
    ], version: Schema.Version(2, 0, 0))

    static func make(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let config: ModelConfiguration
        if inMemory {
            config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        } else {
            let location = try url ?? storeLocation()
            try FileManager.default.createDirectory(at: location.deletingLastPathComponent(),
                                                   withIntermediateDirectories: true)
            config = ModelConfiguration(schema: schema, url: location, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, configurations: [config])
    }

    private static func storeLocation() throws -> URL {
        let files = FileManager.default
        let local = try files.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                  appropriateFor: nil, create: true).appending(path: "default.store")
        let group = files.containerURL(forSecurityApplicationGroupIdentifier: WidgetSnapshotStore.appGroupID)?
            .appending(path: "Library/Application Support/default.store")
        return preferredStore(local: local, group: group, exists: files.fileExists(atPath:))
    }

    /// 同时存在时，沿用已发布组件版本正在写的库，保留另一份原件。
    /// 全新安装的数据库只放在 App 内，组件只读共享快照。
    static func preferredStore(local: URL, group: URL?, exists: (String) -> Bool) -> URL {
        if let group, exists(group.path) { return group }
        return local
    }
}
