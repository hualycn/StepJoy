// 主线程异步操作也会在 await 期间交错。
// 将同步、选线、重置和引导排成先后相接的任务，每位调用者等待自己的操作完成。
// 供 JourneySyncCoordinator 使用。

import Foundation

@MainActor
final class SyncQueue {
    private var tail: Task<Void, Never>?

    func run(_ operation: @escaping @MainActor () async -> Void) async {
        let previous = tail
        let next = Task {
            await previous?.value
            await operation()
        }
        tail = next
        await next.value
    }
}
