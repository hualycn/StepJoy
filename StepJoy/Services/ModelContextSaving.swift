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

    /// 取满足描述符的第一条记录；谓词查不到时退化为内存过滤兜底。
    ///
    /// 关系键路径谓词（如 `$0.route.id == routeID`）在个别系统版本上可能不稳定：
    /// 命中不了时会在内存里再筛一遍，避免"进度明明在库里却读不到"。
    /// 这段兜底原先在进度查询里被复制了三份（线路进度 ×2 + 伙伴进度），统一到这里。
    /// - Parameter fallback: 兜底匹配条件（在已取回的全量结果上执行）。
    func firstMatch<T: PersistentModel>(
        _ descriptor: FetchDescriptor<T>,
        fallback: (T) -> Bool
    ) -> T? {
        if let matched = try? fetch(descriptor).first {
            return matched
        }
        return (try? fetch(FetchDescriptor<T>()))?.first(where: fallback)
    }
}
