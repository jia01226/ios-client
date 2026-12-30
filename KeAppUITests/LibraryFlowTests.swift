import XCTest

final class LibraryFlowTests: XCTestCase {
    private func start(_ night: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-scroll-control", "-ui-test-companion", "-ui-test-memory",
                               "-ui-test-library", "-us.home-reminders.enabled", "NO",
                               "-camellia.selected", "memory", "-app.skin", night ? "night" : "day"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if springboard.alerts.firstMatch.waitForExistence(timeout: 1) {
            let deny = springboard.buttons["不允许"]
            if deny.exists { deny.tap() }
            else if springboard.buttons["Don't Allow"].exists { springboard.buttons["Don't Allow"].tap() }
        }
        tap(app.buttons["tab-drawer"])
        tap(app.buttons["camellia-memory"])
        XCTAssertTrue(app.buttons["library-all"].waitForExistence(timeout: 12))
        return app
    }

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), file: file, line: line)
        element.tap()
    }

    private func capture(_ title: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = title
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func openRun(_ app: XCUIApplication) {
        tap(app.buttons["事件线索"])
        tap(app.buttons["library-trace-fitness"])
        XCTAssertTrue(app.buttons["library-source"].firstMatch.waitForExistence(timeout: 5))
        capture("timeline")
        tap(app.buttons["library-source"].firstMatch)
    }

    func testDirectoryThroughRealMenu() {
        let app = start()
        capture("catalog")
        tap(app.buttons["看总表"])
        XCTAssertTrue(app.staticTexts["点数字查看对应记忆"].waitForExistence(timeout: 5))
        capture("matrix")
        tap(app.navigationBars.buttons.firstMatch)
        tap(app.buttons["library-all"])
        let search = app.textFields["library-search"]
        tap(search)
        search.typeText("2025-05-08")
        XCTAssertTrue(app.staticTexts["共 1 条"].waitForExistence(timeout: 4))
        tap(app.buttons["library-card"].firstMatch)
        XCTAssertTrue(app.staticTexts["公园跑步"].waitForExistence(timeout: 4))
    }

    func testRemoveUndoReopenAndRestore() {
        var app = start(true)
        capture("catalog-night")
        tap(app.buttons["回收站"])
        if app.buttons["library-card"].firstMatch.exists {
            tap(app.buttons["library-card"].firstMatch)
            tap(app.buttons["library-restore"])
        }
        openRun(app)
        tap(app.buttons["library-remove"])
        tap(app.alerts.buttons["取消"])
        tap(app.buttons["library-remove"])
        tap(app.alerts.buttons["移入回收站"])
        tap(app.buttons["撤销"])
        tap(app.buttons["library-source"].firstMatch)
        tap(app.buttons["library-remove"])
        tap(app.alerts.buttons["移入回收站"])
        XCTAssertTrue(app.staticTexts["暂无可见节点"].waitForExistence(timeout: 4))
        app.terminate()
        app = start()
        tap(app.buttons["事件线索"])
        XCTAssertFalse(app.buttons["library-trace-fitness"].exists)
        tap(app.buttons["回收站"])
        XCTAssertTrue(app.buttons["library-card"].firstMatch.waitForExistence(timeout: 4))
        capture("bin")
        tap(app.buttons["library-card"].firstMatch)
        tap(app.buttons["library-restore"])
        XCTAssertTrue(app.staticTexts["回收站是空的"].waitForExistence(timeout: 4))
        openRun(app)
        XCTAssertTrue(app.staticTexts["公园跑步"].waitForExistence(timeout: 5))
    }
}
