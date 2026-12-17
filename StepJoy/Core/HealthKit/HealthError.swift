//
//  HealthError.swift
//  StepJoy
//
//  职责：健康数据相关的错误类型。
//  依赖：无。
//  被谁使用：HealthKitManager、MockHealthDataProvider、MainViewModel。
//

import Foundation

enum HealthError: LocalizedError, Equatable {
    case authorizationDenied
    case dataUnavailable
    case unknown

    var errorDescription: String? {
        switch self {
        case .authorizationDenied:
            return "未授权读取健康数据"
        case .dataUnavailable:
            return "当前设备健康数据不可用"
        case .unknown:
            return "读取健康数据失败"
        }
    }
}