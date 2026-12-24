// 验证首次引导、首页、选线、伙伴和设置的真实交互。
// Debug 启动参数提供独立数据库和健康数据，不改设备权限。
// 在 iOS 模拟器上运行。

import UIKit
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

    private func tabButton(_ identifier: String, title: String, in app: XCUIApplication) -> XCUIElement {
        let identified = app.buttons[identifier]
        if identified.exists { return identified }
        let tab = app.tabBars.buttons[title]
        if tab.exists { return tab }
        return app.buttons.matching(NSPredicate(format: "label == %@ AND hittable == true", title)).firstMatch
    }

    private func routeSearch(in app: XCUIApplication) -> XCUIElement {
        let prompt = "搜索线路 / 章节 / 节点"
        return app.textFields.matching(NSPredicate(
            format: "identifier == %@ OR label == %@ OR placeholderValue == %@", "route.search", prompt, prompt
        )).firstMatch
    }

    private func goBack(from page: String, to previousPage: String, in app: XCUIApplication) {
        let backLabels = ["返回", "Back"]
        let navigationBack = app.navigationBars[page].buttons.matching(
            NSPredicate(format: "label IN %@", backLabels + [previousPage])
        ).firstMatch
        if navigationBack.exists {
            tap(navigationBack)
        } else {
            tap(app.buttons.matching(NSPredicate(format: "label IN %@", backLabels)).firstMatch)
        }
    }

    private func rotate(_ orientation: UIDeviceOrientation, in app: XCUIApplication) {
        XCUIDevice.shared.orientation = orientation
        let window = app.windows.firstMatch
        let resized = expectation(for: NSPredicate { _, _ in
            let size = window.frame.size
            return orientation.isLandscape ? size.width > size.height : size.height > size.width
        }, evaluatedWith: window)
        wait(for: [resized], timeout: 8)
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
        XCTAssertTrue(app.buttons["打开菜单"].waitForExistence(timeout: 8))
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
        tap(tabButton("tab.route", title: "线路", in: app))
        XCTAssertTrue(app.buttons["journey.routePicker"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["journey.routePicker"].label.contains("北京中轴线"))
        tap(app.buttons["journey.routePicker"])
        tap(app.descendants(matching: .any)["route.西安城墙环线"])
        let selected = app.buttons["journey.routePicker"]
        let changed = expectation(for: NSPredicate(format: "label CONTAINS %@", "西安城墙环线"),
                                  evaluatedWith: selected)
        wait(for: [changed], timeout: 6)
        XCTAssertTrue(app.staticTexts["起终点 · 南门·永宁门"].exists)
        XCTAssertTrue(app.staticTexts["线路地图"].exists)
        XCTAssertTrue(app.buttons["全屏查看地图"].exists)
    }

    func testCurrentJourneySwitchButtonAndCancellation() {
        let app = application()
        start(app, skipRoute: true)
        tap(tabButton("tab.route", title: "线路", in: app))
        let picker = app.buttons["journey.routePicker"]
        XCTAssertFalse(picker.exists)
        tap(app.buttons["选择线路"])
        tap(app.descendants(matching: .any)["route.北京中轴线"])

        XCTAssertTrue(picker.waitForExistence(timeout: 6))
        XCTAssertTrue(picker.label.contains("切换线路"))
        XCTAssertFalse(app.navigationBars["线路"].buttons["journey.routePicker"].exists)
        XCTAssertTrue(app.staticTexts["钟鼓楼 → 永定门"].exists)
        tap(app.staticTexts["北京中轴线"])
        tap(app.staticTexts["整体进度"])
        XCTAssertFalse(app.navigationBars["选择线路"].exists)

        tap(picker)
        tap(app.buttons["完成"])
        XCTAssertTrue(picker.waitForExistence(timeout: 6))
        XCTAssertTrue(picker.label.contains("北京中轴线"))
    }

    func testCompletedJourneySwitchesToIndependentChapter() {
        let app = application()
        app.launchArguments += ["-uiDebugScreen", "route", "-routeKm", "2140", "-appAppearance", "dark"]
        app.launch()
        let picker = app.buttons["journey.routePicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        XCTAssertTrue(picker.label.contains("开启新旅程"))
        XCTAssertTrue(app.staticTexts["成都 → 拉萨"].exists)
        XCTAssertEqual(app.otherElements["整体进度"].value as? String, "100.0%")
        XCTAssertEqual(app.otherElements["已走距离"].value as? String, "2140 km")
        XCTAssertTrue(app.staticTexts["已点亮 27/27 个节点"].exists)
        tap(picker)
        let search = routeSearch(in: app)
        tap(search)
        search.typeText("318\n")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "康定→理塘")).firstMatch)

        XCTAssertTrue(app.staticTexts["318川藏线 · 第 2 章"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["康定 → 理塘"].exists)
        XCTAssertTrue(picker.label.contains("切换线路"))
        XCTAssertEqual(app.otherElements["整体进度"].value as? String, "0.0%")
        XCTAssertEqual(app.otherElements["已走距离"].value as? String, "0 km")
        XCTAssertTrue(app.staticTexts["已点亮 0/4 个节点"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "线路页 · 川藏线第 2 章（深色）"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testStartJourneyChooseCompanionAdjustPositionAndVisitDiary() {
        let app = application()
        start(app, skipRoute: false)
        tap(tabButton("tab.companion", title: "伙伴", in: app))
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

    func testJournalDoesNotRevealFutureRewards() {
        let app = application()
        app.launchArguments += ["-uiDebugScreen", "journal"]
        app.launch()
        XCTAssertTrue(app.navigationBars["旅行手账"].waitForExistence(timeout: 8))
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "journal.day.")).firstMatch
        tap(app.buttons["沿途风景"])
        tap(app.segmentedControls.buttons["星夜"])
        XCTAssertTrue(app.segmentedControls.buttons["星夜"].isSelected)
        goBack(from: "敦煌·鸣沙山月牙泉", to: "旅行手账", in: app)
        tap(card)
        XCTAssertTrue(app.navigationBars["旅行明信片"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["postcard.save"].waitForExistence(timeout: 5))
        tap(app.buttons["加入收藏"])
        XCTAssertTrue(app.buttons["取消收藏"].waitForExistence(timeout: 4))
        goBack(from: "旅行明信片", to: "旅行手账", in: app)
        tap(app.segmentedControls.buttons["旅行护照"])
        XCTAssertTrue(app.buttons["journal.place.P0198"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["journal.place.P0199"].exists, "预绘莫高窟不能提前解锁地点章")
        tap(app.segmentedControls.buttons["收藏"])
        XCTAssertTrue(card.waitForExistence(timeout: 5))
    }

    func testCompanionInteractionOutfitMailAndPlan() {
        let app = application()
        app.launchArguments += ["-uiDebugScreen", "friend"]
        app.launch()
        tap(app.buttons["friend.pet"])
        XCTAssertTrue(app.staticTexts["亲密度 1 / 30"].waitForExistence(timeout: 4))
        tap(app.buttons["friend.hello"])
        XCTAssertTrue(app.staticTexts["亲密度 1 / 30"].exists)
        tap(app.buttons["换装"])
        tap(app.buttons["outfit.flower"])
        goBack(from: "伙伴换装", to: "伙伴", in: app)
        tap(app.buttons["friend.mail"])
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "一起出发吧")).firstMatch)
        XCTAssertTrue(app.navigationBars["伙伴来信"].waitForExistence(timeout: 5))
        tap(tabButton("tab.home", title: "首页", in: app))
        if !app.buttons["morning.轻松"].exists { tap(app.buttons["morning.plan"]) }
        tap(app.buttons["morning.轻松"])
        XCTAssertTrue(app.staticTexts["今天 4,200 步"].exists || app.buttons["morning.plan"].label.contains("4,200"))
    }

    func testJournalWeekStoryMapAndReports() {
        let app = application()
        app.launchArguments += ["-uiDebugScreen", "journal"]
        app.launch()
        tap(app.buttons["travel.week"])
        XCTAssertTrue(app.navigationBars["每周挑战"].waitForExistence(timeout: 5))
        goBack(from: "每周挑战", to: "旅行手账", in: app)
        tap(app.buttons["travel.story"])
        tap(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "story.day.")).firstMatch)
        tap(app.buttons["story.choice.0"])
        XCTAssertTrue(app.staticTexts["驼铃渐远，风又把脚印铺平。"].waitForExistence(timeout: 5))
        goBack(from: "沿途故事", to: "沿途故事", in: app)
        goBack(from: "沿途故事", to: "旅行手账", in: app)
        tap(app.buttons["travel.map"])
        XCTAssertTrue(app.navigationBars["足迹地图"].waitForExistence(timeout: 5))
        goBack(from: "足迹地图", to: "旅行手账", in: app)
        tap(app.buttons["travel.report"])
        tap(app.segmentedControls.buttons["年度报告"])
        XCTAssertTrue(app.segmentedControls.buttons["年度报告"].isSelected)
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

    func testHomeNavigationWhileScrolling() {
        let app = application()
        app.launchArguments += ["-uiDebugScreen", "home", "-appAppearance", "dark"]
        app.launch()

        let home = app.navigationBars["首页"]
        let menu = home.buttons["打开菜单"]
        let landscape = app.buttons["查看沿途风景，成都·天府广场"]
        XCTAssertTrue(landscape.waitForExistence(timeout: 8))
        XCTAssertTrue(menu.isHittable)
        // 从问候区向下拖过刷新阈值，短距离快划可能只触发回弹。
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.82))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        app.swipeUp(velocity: .fast)
        XCTAssertTrue(app.buttons["近 7 天距离"].isHittable)
        XCTAssertTrue(home.staticTexts["首页"].isHittable)
        XCTAssertTrue(menu.isHittable)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "首页上划至近 7 天（深色）"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        tap(menu)
        tap(app.buttons["完成"])
        tap(landscape)
        let detail = app.navigationBars["成都·天府广场"]
        XCTAssertTrue(detail.waitForExistence(timeout: 6))
        XCTAssertFalse(detail.buttons["打开菜单"].exists)
        goBack(from: "成都·天府广场", to: "首页", in: app)
        XCTAssertTrue(menu.waitForExistence(timeout: 6))
        XCTAssertTrue(menu.isHittable)
    }

    // 系统可能将导航操作和标签放在同一侧。三点必须能直接打开原菜单。
    func testMenuAndFourTabsInSystemBars() {
        let app = application()
        app.launchArguments += ["-uiDebugScreen", "home"]
        app.launch()
        let menu = app.buttons["打开菜单"]
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        XCTAssertTrue(menu.isHittable)
        tap(menu)
        XCTAssertTrue(app.buttons["menu.settings"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["menu.privacy"].exists)
        tap(app.buttons["完成"])
        tap(tabButton("tab.route", title: "线路", in: app))
        tap(app.buttons["journey.routePicker"])
        XCTAssertTrue(routeSearch(in: app).waitForExistence(timeout: 5))
        tap(app.buttons["完成"])
        tap(tabButton("tab.companion", title: "伙伴", in: app))
        XCTAssertTrue(app.buttons["friend.pet"].waitForExistence(timeout: 5))
        tap(tabButton("tab.journal", title: "手账", in: app))
        XCTAssertTrue(app.buttons["travel.map"].waitForExistence(timeout: 5))
        tap(tabButton("tab.home", title: "首页", in: app))
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
    }

    func testHomeTrendAndMenuSurviveRotation() {
        let app = application()
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launchArguments += ["-uiDebugScreen", "home"]
        app.launch()

        let menu = app.buttons["打开菜单"]
        let distance = app.buttons["近 7 天距离"]
        XCTAssertTrue(menu.waitForExistence(timeout: 8))
        for _ in 0..<5 where !distance.isHittable { app.swipeUp() }
        XCTAssertTrue(distance.isHittable)
        tap(distance)
        XCTAssertTrue(distance.isSelected)

        rotate(.landscapeLeft, in: app)
        XCTAssertTrue(distance.isSelected)
        XCTAssertTrue(menu.isHittable)
        tap(menu)
        XCTAssertTrue(app.buttons["menu.settings"].waitForExistence(timeout: 6))

        rotate(.portrait, in: app)
        XCTAssertTrue(app.buttons["menu.settings"].isHittable)
        tap(app.buttons["完成"])
        let menuIsReachable = expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: menu)
        wait(for: [menuIsReachable], timeout: 6)
        XCTAssertTrue(distance.isSelected)
    }

    func testRouteSearchSurvivesRotation() {
        let app = application()
        XCUIDevice.shared.orientation = .portrait
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launchArguments += ["-uiDebugScreen", "route"]
        app.launch()

        tap(app.buttons["journey.routePicker"])
        let search = routeSearch(in: app)
        let chapter = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "康定→理塘")).firstMatch
        tap(search)
        search.typeText("318\n")
        XCTAssertTrue(chapter.waitForExistence(timeout: 6))

        rotate(.landscapeLeft, in: app)
        XCTAssertEqual(search.value as? String, "318")
        rotate(.portrait, in: app)
        XCTAssertEqual(search.value as? String, "318")

        tap(chapter)
        let picker = app.buttons["journey.routePicker"]
        let selectedChapter = expectation(for: NSPredicate(format: "label CONTAINS %@", "318川藏线 · 第 2 章"),
                                          evaluatedWith: picker)
        wait(for: [selectedChapter], timeout: 6)
    }

    func testMenuAndPrivacy() {
        let app = application()
        start(app, skipRoute: true)
        app.swipeUp()
        let menu = app.buttons["打开菜单"]
        tap(menu)
        tap(app.buttons["menu.privacy"])
        XCTAssertTrue(app.navigationBars["数据与隐私"].waitForExistence(timeout: 6))
        tap(app.buttons["完成"])
        tap(menu)
        tap(app.buttons["menu.settings"])
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 6))
        tap(app.buttons["完成"])
        XCTAssertTrue(menu.waitForExistence(timeout: 6))
    }

    func testLaunchPerformance() {
        let app = application()
        measure(metrics: [XCTApplicationLaunchMetric()]) { app.launch() }
    }
}
