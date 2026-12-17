//
//  AppDiagnostics.swift
//  StepJoy
//
//  职责：启动期诊断状态（目前只有"持久化容器降级"这一项）。
//       由 StepJoyApp 在容器构造失败时写入，UI 读取后给出可见提示——
//       之前的做法只写日志，用户看到的是"数据全没了"却没有任何解释。
//  依赖：无。
//  被谁使用：StepJoyApp（写入）、HomeTab（展示）。
//

import Foundation

enum AppDiagnostics {
    /// 持久化容器创建失败的原因；nil 表示本地存储正常。
    /// 进程级、启动时确定，之后不再变化，因此视图直接读取即可，不需要额外的响应式状态。
    private(set) static var storageFallbackReason: String?

    static var isStorageDegraded: Bool { storageFallbackReason != nil }

    static func markStorageFallback(reason: String) {
        storageFallbackReason = reason
    }
}
