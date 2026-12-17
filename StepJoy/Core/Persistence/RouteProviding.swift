//
//  RouteProviding.swift
//  StepJoy
//
//  职责：抽象线路列表读取。
//  依赖：Route。
//  被谁使用：MainViewModel；真实实现 SwiftDataRouteProvider，Mock 实现 MockRouteProvider。
//

import Foundation

protocol RouteProviding {
    func loadRoutes() throws -> [Route]
}