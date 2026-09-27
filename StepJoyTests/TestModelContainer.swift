//
//  TestModelContainer.swift
//  StepJoyTests
//
//  职责：测试用的内存 SwiftData 容器脚手架（全测试目标唯一一份）。
//
//  关键点：容器必须由调用方（测试用例）长期持有。`ModelContext` 不保证持有它所属的
//  `ModelContainer`，若只把 `container.mainContext` 传出去，容器会在脚手架函数返回后释放，
//  之后再 fetch/save 会让 SwiftData 直接 trap（EXC_BREAKPOINT）——
//  表现就是"一跑测试就弹出「StepJoy 意外退出」崩溃报告"。
//
//  因此这里刻意把容器与 context 一起返回，并要求调用方持有本对象本身。
//

import Foundation
import SwiftData

@MainActor
final class TestModelContainer {
    let container: ModelContainer

    var context: ModelContext { container.mainContext }

    /// - Parameter models: 该测试需要的模型集合（给最小集合即可）。
    init(models: [any PersistentModel.Type]) throws {
        let schema = Schema(models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        container = try ModelContainer(for: schema, configurations: [configuration])
    }
}
