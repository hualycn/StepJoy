//
//  StoreError.swift
//  StepJoy
//
//  职责：持久化相关的错误类型。
//  依赖：无。
//  被谁使用：SwiftDataProgressStore。
//

import Foundation

enum StoreError: LocalizedError {
    case saveFailed
    case loadFailed

    var errorDescription: String? {
        switch self {
        case .saveFailed:
            return "进度保存失败"
        case .loadFailed:
            return "进度读取失败"
        }
    }
}