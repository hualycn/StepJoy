//
//  CelebrationRule.swift
//  StepJoy
//
//  职责：抽象庆祝触发规则。
//  依赖：RouteProgressResult。
//  被谁使用：MainViewModel；默认实现 NodeCrossedRule，未来可加 DailyGoalRule、StreakRule。
//

import Foundation

protocol CelebrationRule {
    func shouldCelebrate(from previous: RouteProgressResult, to current: RouteProgressResult) -> Bool
}