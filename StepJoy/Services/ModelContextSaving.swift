//
//  ModelContextSaving.swift
//  StepJoy
//
//  职责：SwiftData 保存的统一入口：保存失败时记录日志，替代到处 try? 的静默吞错。
//  依赖：SwiftData、OSLog。
//  被谁使用：RootTabView、DiaryListView、MainViewModel、CompanionProgressService、DiaryGenerator。
//

import Foundation
import OSLog
import SwiftData

private let modelSaveLogger = Logger(subsystem: "cn.hualy.app.StepJoy", category: "swiftdata")

extension ModelContext {
    /// 保存挂起改动；失败只记日志，不打断 UI 流程。
    /// - Parameter source: 出错时用于定位的调用点，默认取调用方函数名。
    func saveAndLog(_ source: String = #function) {
        do {
            try save()
        } catch {
            modelSaveLogger.error(
                "SwiftData 保存失败（\(source, privacy: .public)）: \(error.localizedDescription, privacy: .public)"
            )
        }
    }
}
