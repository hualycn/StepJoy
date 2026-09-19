//
//  RouteError.swift
//  StepJoy
//
//  职责：线路相关的错误类型。
//  依赖：无。
//  被谁使用：RouteProviding 实现。
//

import Foundation

enum RouteError: LocalizedError {
    case notFound

    var errorDescription: String? {
        switch self {
        case .notFound:
            return "未找到线路"
        }
    }
}