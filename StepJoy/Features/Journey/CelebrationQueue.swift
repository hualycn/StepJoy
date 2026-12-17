// 将本次跨过的节点依次加入提示队列。
// 依赖 CelebrationRule，终点只展示完赛提示。
// 供 RouteProgressService 更新，RootTabView 消费。

import Foundation
import Observation

@MainActor @Observable
final class CelebrationQueue {
    private let celebrationRules: [CelebrationRule]
    private var celebrationQueue: [RouteNode] = []
    var celebratedNode: RouteNode? { celebrationQueue.first }
    private(set) var finishedRouteName: String?

    init(rules: [CelebrationRule]) {
        celebrationRules = rules
    }

    func reset() {
        celebrationQueue = []
        finishedRouteName = nil
    }

    func clearCelebration() {
        if finishedRouteName != nil {
            finishedRouteName = nil
            return
        }
        guard !celebrationQueue.isEmpty else { return }
        celebrationQueue.removeFirst()
    }

    func enqueue(from previous: RouteProgressResult, to current: RouteProgressResult,
                 segments: [RouteSegment], route: Route?) {
        guard celebrationRules.contains(where: { $0.shouldCelebrate(from: previous, to: current) }) else { return }
        let start = previous.nextIndex ?? 0
        let end = current.nextIndex ?? segments.count
        let didFinishRoute = current.nextIndex == nil
        let lastCelebratedNodeIndex = didFinishRoute ? end - 1 : end
        if start < lastCelebratedNodeIndex {
            for index in start..<lastCelebratedNodeIndex where segments.indices.contains(index) {
                celebrationQueue.append(segments[index].node)
            }
        }
        if didFinishRoute, let routeName = route?.name {
            finishedRouteName = routeName
        }
    }
}
