//
//  SwiftDataRouteProvider.swift
//  StepJoy
//
//  职责：从 SwiftData 查询线路列表（RouteProviding 的真实实现）。
//  依赖：ModelContext、Route。
//  被谁使用：AppContainer 组装，供 MainViewModel 使用。
//

import Foundation
import SwiftData

final class SwiftDataRouteProvider: RouteProviding {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func loadRoutes() throws -> [Route] {
        var descriptor = FetchDescriptor<Route>()
        descriptor.sortBy = [SortDescriptor(\Route.name)]
        return try context.fetch(descriptor)
    }
}