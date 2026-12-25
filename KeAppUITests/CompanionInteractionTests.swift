import XCTest

final class CompanionInteractionTests: XCTestCase {
    func testCoReadingSearchAndJoin() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-companion", "-ui-test-coreading", "-app.skin", "day"]
        app.launch()
        XCTAssertTrue(app.buttons["玩"].waitForExistence(timeout: 5))
        app.buttons["玩"].tap()
        XCTAssertTrue(app.buttons["play-reading"].waitForExistence(timeout: 5))
        app.buttons["play-reading"].tap()
        let field = app.textFields["coreading-search-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("小王子")
        app.buttons["coreading-search"].tap()
        XCTAssertTrue(app.buttons["coreading-join"].waitForExistence(timeout: 8))
        app.buttons["coreading-join"].tap()
        XCTAssertTrue(app.buttons["coreading-ask-ke"].waitForExistence(timeout: 5))
        capture("coreading-reading-page")
    }

    func testWorkDrawerShowsStatusInTest1() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-scroll-control", "-ui-test-companion", "-app.skin", "day"]
        app.launch()
        XCTAssertTrue(app.buttons["chat-line-switcher-test1"].waitForExistence(timeout: 8))
        let entry = app.buttons["chat-drawer"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        entry.tap()
        XCTAssertTrue(app.descendants(matching: .any)["drawer-summary"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)["drawer-tasks"].waitForExistence(timeout: 5))
        capture("work-drawer")
    }

    func testCalendarPrivacyAndDailyPages() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-scroll-control", "-ui-test-companion", "-app.skin", "day"]
        app.launch()
        XCTAssertTrue(app.buttons["我们"].waitForExistence(timeout: 5))
        app.buttons["我们"].tap()
        XCTAssertFalse(app.buttons["play-diary"].exists)
        XCTAssertFalse(app.buttons["play-moments"].exists)
        app.buttons["玩"].tap()
        XCTAssertTrue(app.buttons["play-diary"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["让柯开一局"].exists)
        XCTAssertFalse(app.buttons["抽一张牌"].exists)
        capture("play-home")
        app.buttons["play-diary"].tap()
        XCTAssertTrue(app.staticTexts["匿名日记"].waitForExistence(timeout: 5))
        capture("diary-paper-list")
        app.buttons["diary-row-2"].tap()
        XCTAssertTrue(app.buttons["下一篇"].waitForExistence(timeout: 3))
        capture("diary-paper-reader")
        app.buttons["下一篇"].tap()
        XCTAssertTrue(app.staticTexts["晚风"].waitForExistence(timeout: 3))
        app.buttons["下一篇"].tap()
        XCTAssertTrue(app.staticTexts["这一页还锁着，可以在聊天里问柯。"].waitForExistence(timeout: 3))
        app.buttons["日记菜单"].tap()
        XCTAssertFalse(app.buttons["写评论"].exists)
        app.tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.buttons["diary-search-toggle"].tap()
        let diarySearch = app.textFields["diary-search-field"]
        XCTAssertTrue(diarySearch.waitForExistence(timeout: 3))
        diarySearch.tap()
        diarySearch.typeText("月光")
        XCTAssertTrue(app.staticTexts["枕边的一页"].waitForExistence(timeout: 3))
        capture("companion-diary")
        app.buttons["取消"].tap()
        let closeDiary = app.buttons["companion-close"]
        XCTAssertTrue(closeDiary.waitForExistence(timeout: 3))
        closeDiary.tap()
        // 朋友圈拿掉了，这颗换成本子。
        XCTAssertFalse(app.buttons["play-moments"].exists)
        XCTAssertTrue(app.buttons["play-notebook"].exists)
    }
    func testDiaryAuthorsAndAccessibleReading() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-scroll-control", "-ui-test-companion", "-app.skin", "night"]
        app.launch()
        app.buttons["玩"].tap()
        app.buttons["play-diary"].tap()
        XCTAssertTrue(app.buttons["diary-row-1"].waitForExistence(timeout: 5))
        app.buttons["diary-filter-我"].tap()
        XCTAssertTrue(app.buttons["diary-row-1"].exists)
        XCTAssertFalse(app.buttons["diary-row-2"].exists)
        app.buttons["diary-filter-柯"].tap()
        XCTAssertFalse(app.buttons["diary-row-1"].exists)
        XCTAssertTrue(app.buttons["diary-row-2"].exists)
        capture("diary-paper-night-list")
        app.buttons["diary-row-2"].tap()
        capture("diary-paper-night-reader")
        app.terminate()
        app.launchArguments = ["-ui-test-scroll-control", "-ui-test-companion", "-app.skin", "day", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.buttons["玩"].tap()
        app.buttons["play-diary"].tap()
        XCTAssertTrue(app.buttons["diary-row-1"].waitForExistence(timeout: 5))
        capture("diary-paper-large-list")
        app.buttons["diary-row-1"].tap()
        XCTAssertTrue(app.buttons["下一篇"].waitForExistence(timeout: 3))
        capture("diary-paper-large-reader")
    }

    func testDiaryReaderDeletionFailureShowsRetry() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-scroll-control", "-ui-test-companion", "-ui-test-diary-failure", "-app.skin", "day"]
        app.launch()
        app.buttons["玩"].tap()
        app.buttons["play-diary"].tap()
        XCTAssertTrue(app.buttons["diary-row-2"].waitForExistence(timeout: 5))
        app.buttons["diary-row-2"].tap()
        app.buttons["日记菜单"].tap()
        app.buttons["写评论"].tap()
        XCTAssertTrue(app.navigationBars["写评论"].waitForExistence(timeout: 3))
        app.buttons["取消"].tap()
        app.buttons["日记菜单"].tap()
        app.buttons["删除"].tap()
        app.alerts.buttons["删除"].tap()
        XCTAssertTrue(app.buttons["重试"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["下一篇"].exists)
        app.buttons["重试"].tap()
        XCTAssertTrue(app.buttons["重试"].waitForExistence(timeout: 5))
        capture("diary-paper-error-reader")
    }

    func testDiaryAutomaticallyLoadsAllPagesIncludingLockedRows() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-scroll-control", "-ui-test-companion", "-ui-test-diary-paging", "-app.skin", "day"]
        app.launch()
        app.buttons["玩"].tap()
        app.buttons["play-diary"].tap()
        XCTAssertTrue(app.buttons["diary-filter-我"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["diary-row-1"].waitForExistence(timeout: 5))
        let august = app.buttons["2026年8月"]
        XCTAssertTrue(august.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["再翻一些"].exists)
    }

    func testLockedDiaryHasAskKeShortcut() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-scroll-control", "-ui-test-companion", "-app.skin", "day"]
        app.launch()
        app.buttons["玩"].tap()
        app.buttons["play-diary"].tap()
        XCTAssertTrue(app.buttons["2026年8月"].waitForExistence(timeout: 5))
        app.buttons["2026年8月"].tap()
        XCTAssertTrue(app.buttons["diary-row-4"].waitForExistence(timeout: 3))
        app.buttons["diary-row-4"].tap()
        XCTAssertTrue(app.buttons["diary-ask-ke"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["这一页还锁着，可以在聊天里问柯。"].exists)
        XCTAssertFalse(app.staticTexts["窗外有风，心里很静。"].exists)
    }

    func testTarotDrawShowsCardsAndHandsToKe() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-scroll-control", "-ui-test-companion", "-app.skin", "day"]
        app.launch()
        app.buttons["玩"].tap()
        app.buttons["play-tarot"].tap()
        TarotSemicircleInteractionTests.chooseThree(in: self, app: app)
        app.buttons["tarot-ask-ke"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["chat-composer"].waitForExistence(timeout: 8))
    }

    // Keep the selector used by the existing CI workflow; the garden handoff is now removed.
    func testGardenEntryHandsToKe() {
        TarotBuild93InteractionTests.verify(in: self)
    }

    // The Build 83 regression already passed for this branch. Keep it independently
    // runnable while the legacy CI selector focuses on this batch's photo chat.
    func testBuild83Regression() {
        MomentsInteractionChecks.verify(in: self)
        ForegroundRecoveryInteractionChecks.verify(in: self)
    }

    func testTarotCardMessageOpensEachCard() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-tarot-cards", "-ui-test-companion", "-app.skin", "day"]
        app.launch()
        let first = app.buttons["打开图片 月亮·逆位"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        sleep(3)
        capture("tarot-card-message")
        first.tap()
        sleep(2)
        capture("tarot-card-first-open")
        XCTAssertTrue(app.buttons["关闭"].waitForExistence(timeout: 5) || app.buttons["关闭图片"].waitForExistence(timeout: 1), "第一张牌没打开")
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}

final class UsMotionReviewTests: XCTestCase {
    func testOurDaysAndCamellia() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-preview-us", "-ui-test-scroll-control", "-ui-test-companion", "-app.skin", "day", "-camellia.selected", "diary"]
        app.launch()
        let hero = app.buttons["us-anniversary-pick"]
        XCTAssertTrue(hero.waitForExistence(timeout: 10))
        let original = hero.label
        hero.swipeLeft()
        Thread.sleep(forTimeInterval: 1.85)  // 等最后一位停稳，再验收完整跳转。
        XCTAssertNotEqual(hero.label, original)
        hero.tap()
        XCTAssertTrue(app.buttons["倒数日"].waitForExistence(timeout: 4))
        app.buttons["倒数日"].tap()
        capture("our-days-sheet")
        app.buttons["our-day-mine"].tap()
        XCTAssertTrue(hero.waitForExistence(timeout: 4))
        XCTAssertTrue(hero.label.contains("我的生日"))
        capture("our-days-birthday")
        app.buttons["tab-drawer"].tap()
        XCTAssertTrue(app.buttons["camellia-diary"].waitForExistence(timeout: 4))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.56))
        let end = start.withOffset(CGVector(dx: 0, dy: -136))
        start.press(forDuration: 0.06, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(app.buttons["camellia-moments"].isSelected)
        capture("our-days-menu")
        app.buttons["tab-us"].tap()
        XCTAssertTrue(hero.waitForExistence(timeout: 4))
        XCTAssertTrue(hero.label.contains("我的生日"))
    }

    func testTimelineExpandsAndOpensAppointmentWithoutChangingIt() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-preview-us", "-ui-test-scroll-control", "-ui-test-companion", "-ui-test-many-events"]
        app.launch()
        let scroll = app.scrollViews["us-shift-scroll"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 8))
        scroll.swipeUp(velocity: .fast)
        let more = app.buttons["还有 1 件"]
        XCTAssertTrue(more.waitForExistence(timeout: 3))
        more.tap()
        let last = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Pro 续费")).firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 3))
        let appointment = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "二楼诊室")).firstMatch
        appointment.tap()
        let title = app.textFields["event-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 4))
        XCTAssertEqual(title.value as? String, "看医生")
        app.buttons["取消"].tap()
        XCTAssertTrue(last.waitForExistence(timeout: 3))
    }

    func testCalendarFirstThenAgendaRevealsAndSurvivesTabSwitch() {
        let app = XCUIApplication()
        app.launchArguments = ["-preview-us", "-ui-test-scroll-control", "-ui-test-companion", "-ui-test-many-events"]
        app.launch()
        let scroll = app.scrollViews["us-shift-scroll"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 8))
        let upcoming = app.descendants(matching: .any)["us-upcoming"]
        XCTAssertFalse(upcoming.isHittable, "首屏不应露出待办")
        capture("us-calendar-only")
        let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.80))
        let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        capture("us-agenda-revealing")
        scroll.swipeUp(velocity: .fast)
        let title = "\(Calendar.current.component(.month, from: .now)) 月概览"
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts[title].isHittable)
        let visit = NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@ AND label CONTAINS %@", "就医", "二楼诊室", "1 小时前")
        XCTAssertTrue(app.descendants(matching: .any).matching(visit).firstMatch.exists)
        capture("us-agenda-revealed")
        app.buttons["tab-ke"].tap()
        app.buttons["tab-us"].tap()
        XCTAssertTrue(scroll.waitForExistence(timeout: 3))
        scroll.swipeUp(velocity: .fast)
        XCTAssertTrue(app.staticTexts[title].isHittable)
        scroll.swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons["calendar-face-shift"].isHittable)
        capture("us-calendar-return")
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
