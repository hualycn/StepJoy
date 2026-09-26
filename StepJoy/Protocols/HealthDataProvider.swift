//
//  HealthDataProvider.swift
//  StepJoy
//
//  职责：抽象健康数据读取（授权、累计总量、区间增量、变化监听）。
//  依赖：HealthSnapshot。
//  被谁使用：MainViewModel；真实实现 HealthKitManager，Mock 实现 MockHealthDataProvider。
//

import Foundation

protocol HealthDataProvider {
    func requestAuthorization() async throws
    func fetchTotal(from: Date, to: Date) async throws -> HealthSnapshot
    /// 拉取自上次同步以来新增的步数与距离。
    /// - Parameters:
    ///   - from: 增量下界；仅在 `anchor` 为空（首次同步）时用于限定历史起点。
    ///   - anchor: 上次同步返回的锚点。有锚点时按样本去重，保证每笔数据只计一次。
    func fetchIncrement(from: Date, anchor: HealthSyncAnchor) async throws -> HealthIncrement

    /// 查询用户是否尚未对健康数据读取权限做出决定。
    /// 返回 true：仍可调用 requestAuthorization() 触发系统授权弹窗；
    /// 返回 false：用户已决定（允许/拒绝/禁用），系统不会再弹窗，需引导前往系统设置手动开启。
    func isAuthorizationUndetermined() async -> Bool

    /// 开始监听步数/距离变化。数据在系统健康库中发生变化时调用 onChange（不保证在主线程）。
    /// 重复调用应保持幂等：已在监听时仅更新回调，不应重复注册查询。
    func startObservingChanges(onChange: @escaping () -> Void)

    /// 停止变化监听并释放底层查询。
    func stopObservingChanges()
}
