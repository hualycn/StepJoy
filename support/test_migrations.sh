#!/bin/bash
# 用已发布版本的模型写入独立的 SQLite 库，再用当前模型打开并校验。需要完整 Git 历史。
set -euo pipefail
cd "$(dirname "$0")/.."
device=${1:?请传入已启动的 iOS 模拟器 UDID}
temp=$(mktemp -d /tmp/StepJoyMigration.XXXXXX)
trap 'rm -rf "$temp"' EXIT
compile() {
    xcrun --sdk iphonesimulator swiftc -parse-as-library -module-name StepJoy \
        -swift-version 5 -default-isolation MainActor -target "$(uname -m)-apple-ios17.6-simulator" "$@"
}
models=(RouteNode Route RouteSegment RouteProgress AppState Companion CompanionRouteProgress OvertakeEvent CompanionDiary DailyStepRecord)
sources=()
for model in "${models[@]}" RouteSelectionPeriod AppDatabase SeedData SeedDataImporter; do
    sources+=("$(find StepJoy -name "$model.swift")")
done
cat >"$temp/Check.swift" <<'SWIFT'
import SwiftData
import Foundation
@main struct Check {
    @MainActor static func main() throws {
        let db = try AppDatabase.make(url: URL(fileURLWithPath: CommandLine.arguments[1]))
        let context = db.mainContext
        try SeedDataImporter.seedIfNeeded(context: context)
        let states = try context.fetch(FetchDescriptor<AppState>())
        let count = try context.fetchCount(FetchDescriptor<Route>())
        guard states.count == 1, let route = states.first?.currentRoute,
              route.name == "北京三环", route.progress?.totalSteps == 1000,
              route.progress?.totalDistance == 700, count == SeedData.routes.count
        else { print("FAIL"); exit(1) }
    }
}
SWIFT
compile "${sources[@]}" StepJoyWidgetShared/{WidgetSnapshot,WidgetSnapshotStore,Formatters}.swift "$temp/Check.swift" -o "$temp/check"
for commit in fbe28d7 1fb9ab0 b275893; do
    dir=$temp/$commit
    mkdir "$dir"
    types=""
    for model in "${models[@]}"; do
        if git cat-file -e "$commit:StepJoy/Models/$model.swift" 2>/dev/null; then
            git show "$commit:StepJoy/Models/$model.swift" >"$dir/$model.swift"
            types+="$model.self, "
        fi
    done
    cat >"$dir/Write.swift" <<SWIFT
import SwiftData
import Foundation
@main struct Write {
    @MainActor static func main() throws {
        let schema = Schema([$types])
        let config = ModelConfiguration(schema: schema, url: URL(fileURLWithPath: CommandLine.arguments[1]), cloudKitDatabase: .none)
        let db = try ModelContainer(for: schema, configurations: [config])
        let route = Route(name: "北京三环", totalDistance: 48000)
        db.mainContext.insert(route)
        db.mainContext.insert(RouteProgress(totalSteps: 1000, totalDistance: 700, route: route))
        db.mainContext.insert(AppState(currentRoute: route, lastSyncAt: .now))
        try db.mainContext.save()
    }
}
SWIFT
    compile "$dir"/*.swift -o "$dir/write"
    xcrun simctl spawn "$device" "$dir/write" "$dir/default.store"
    xcrun simctl spawn "$device" "$temp/check" "$dir/default.store"
    xcrun simctl spawn "$device" "$temp/check" "$dir/default.store"
    echo "$commit → 当前版本，迁移和重开通过"
done
