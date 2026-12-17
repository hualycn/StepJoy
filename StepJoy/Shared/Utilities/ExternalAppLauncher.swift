//
//  ExternalAppLauncher.swift
//  StepJoy
//
//  职责：打开外部 App / 网页链接。自定义 scheme 能唤起目标 App 时直接进 App，
//       唤起失败（未安装 / scheme 变更）自动回退到网页地址，避免"点了没反应"。
//  依赖：UIKit。
//  被谁使用：SideMenu（反馈与联系页的小红书入口）。
//

import OSLog
import UIKit

/// 外部链接打开器。
///
/// 为什么用 `open` 的回调判断、而不是 `canOpenURL`：
/// `canOpenURL` 要求先把 scheme 声明进 Info.plist 的 `LSApplicationQueriesSchemes`，
/// 而该列表有 50 项上限，第三方未公开的 scheme 不该占用名额；`open` 的成功回调本身
/// 就足以说明有没有 App 接管这次跳转，因此无需声明，也不会误判。
enum ExternalAppLauncher {

    private static let logger = Logger(subsystem: "cn.hualy.app.StepJoy", category: "externalLink")

    /// 优先唤起 App，失败后回退网页版。
    /// - Parameters:
    ///   - appURL: 自定义 scheme 链接；传 nil 表示直接打开网页。
    ///   - fallbackURL: 网页链接，App 未安装时使用。
    ///   - completion: App 与网页任一打开成功即为 true；两者都失败为 false。
    static func open(appURL: URL?, fallbackURL: URL?, completion: ((Bool) -> Void)? = nil) {
        guard let appURL else {
            openInBrowser(fallbackURL, completion: completion)
            return
        }

        UIApplication.shared.open(appURL, options: [:]) { didOpen in
            guard didOpen else {
                logger.info("唤起 App 失败，回退网页：\(appURL.absoluteString, privacy: .public)")
                openInBrowser(fallbackURL, completion: completion)
                return
            }
            completion?(true)
        }
    }

    /// 用系统默认方式打开网页链接（安装了对应 App 且支持通用链接时，系统会直接跳进 App）。
    private static func openInBrowser(_ url: URL?, completion: ((Bool) -> Void)?) {
        guard let url else {
            completion?(false)
            return
        }
        UIApplication.shared.open(url, options: [:]) { didOpen in
            completion?(didOpen)
        }
    }
}
