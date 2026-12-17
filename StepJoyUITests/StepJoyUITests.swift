// 验证首次引导、首页、选线、伙伴和设置的真实交互。
// Debug 启动参数提供独立数据库和健康数据，不改设备权限。
// 在 iOS 模拟器上运行。

import XCTest

@MainActor
final class StepJoyUITests: XCTestCase {
    private func application() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        return app
    }

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "未找到 \(element)", file: file, line: line)
        element.tap()
    }

    private func start(_ app: XCUIApplication, skipRoute: Bool) {
        app.launch()
        tap(app.buttons["开始"])
        tap(app.buttons["暂不授权，先看看"])
        if skipRoute {
            tap(app.buttons["暂时跳过，稍后在线路页选择"])
        } else {
            tap(app.buttons["onboarding.route.北京中轴线"])
            tap(app.buttons["下一步"])
        }
        tap(app.buttons["暂不选择，直接开始"])
        tap(app.buttons[skipRoute ? "先开始，稍后选线路" : "开始走路"])
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 8))
    }

    func testChooseRouteAfterSkippingAndOpenSettings() {
        let app = application()
        start(app, skipRoute: true)
        tap(app.buttons["home.chooseRoute"])
        tap(app.descendants(matching: .any)["route.北京中轴线"])
        tap(app.buttons["修改每日步数目标"])
        tap(app.buttons["自定义目标…"])
        let goal = app.alerts.textFields.firstMatch
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        goal.tap()
        goal.typeText("0")
        tap(app.alerts.buttons["确定"])
        tap(app.buttons["深色"])
        tap(app.buttons["跟随系统"])
        tap(app.buttons["完成"])
        tap(app.tabBars.buttons["线路"])
        XCTAssertTrue(app.buttons["journey.routePicker"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["journey.routePicker"].label.contains("北京中轴线"))
        tap(app.buttons["journey.routePicker"])
        tap(app.descendants(matching: .any)["route.西安城墙环线"])
        let selected = app.buttons["journey.routePicker"]
        let changed = expectation(for: NSPredicate(format: "label CONTAINS %@", "西安城墙环线"),
                                  evaluatedWith: selected)
        wait(for: [changed], timeout: 6)
    }

    func testStartJourneyChooseCompanionAdjustPositionAndVisitDiary() {
        let app = application()
        start(app, skipRoute: false)
        tap(app.tabBars.buttons["伙伴"])
        tap(app.buttons["选择伙伴"])
        tap(app.buttons["开始同行"])
        let adjust = app.buttons["调整伙伴位置"]
        XCTAssertTrue(adjust.waitForExistence(timeout: 6))
        if !adjust.isHittable { app.swipeUp() }
        tap(adjust)
        tap(app.buttons["前进到下一站"])
        tap(app.buttons["确认调整"])
        let diary = app.buttons["旅行日记"]
        if !diary.isHittable { app.swipeUp() }
        tap(diary)
        XCTAssertTrue(app.navigationBars["旅行日记"].waitForExistence(timeout: 6))
    }

    func testAdjustCompanionOnLongRoute() throws {
        let app = application()
        app.launchArguments += ["-uiDebugScreen", "position", "-companionKm", "250"]
        app.launch()
        let slider = app.sliders.firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 8))
        XCTAssertEqual(slider.value as? String, "250.0 公里")
        tap(app.buttons["回到起点"])
        XCTAssertEqual(slider.value as? String, "0.0 公里")
        let thumb = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: 0.5))
        let center = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        thumb.press(forDuration: 0.15, thenDragTo: center)
        let value = try XCTUnwrap(slider.value as? String)
        let kilometers = try XCTUnwrap(Double(value.prefix { $0.isNumber || $0 == "." }))
        XCTAssertEqual(kilometers, 1_070, accuracy: 100)
        tap(app.buttons["回到起点"])
        tap(app.buttons["前进 100 米"])
        XCTAssertEqual(slider.value as? String, "0.1 公里")
        tap(app.buttons["确认调整"])
        let position = app.descendants(matching: .any)["伙伴当前在 0.1 公里处"]
        XCTAssertTrue(position.waitForExistence(timeout: 6))
    }

    func testMenuAndPrivacy() {
        let app = application()
        start(app, skipRoute: true)
        tap(app.buttons["打开菜单"])
        tap(app.buttons["menu.privacy"])
        XCTAssertTrue(app.navigationBars["数据与隐私"].waitForExistence(timeout: 6))
        tap(app.buttons["完成"])
        tap(app.buttons["打开菜单"])
        tap(app.buttons["menu.settings"])
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 6))
        tap(app.buttons["完成"])
        XCTAssertTrue(app.buttons["打开菜单"].waitForExistence(timeout: 6))
    }

    func testLaunchPerformance() {
        let app = application()
        measure(metrics: [XCTApplicationLaunchMetric()]) { app.launch() }
    }
}
