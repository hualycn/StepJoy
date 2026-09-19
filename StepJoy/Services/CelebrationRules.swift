//
//  CelebrationRules.swift
//  StepJoy
//
//  职责：庆祝触发规则实现（跨节点触发）。
//  依赖：CelebrationRule、RouteProgressResult。
//  被谁使用：AppContainer 默认注入 MainViewModel。
//

import Foundation

struct NodeCrossedRule: CelebrationRule {
    func shouldCelebrate(from previous: RouteProgressResult, to current: RouteProgressResult) -> Bool {
        previous.nextIndex != current.nextIndex
    }
}