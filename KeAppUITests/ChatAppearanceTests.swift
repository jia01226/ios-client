import XCTest

final class ChatAppearanceTests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testAppearanceSettingsCoverChatAndChoicesReturnToChat() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-scroll-control"]
        app.launch()
        XCTAssertTrue(app.buttons["打开聊天设置"].waitForExistence(timeout: 5))
        app.buttons["打开聊天设置"].tap()
        let bar = app.descendants(matching: .any).matching(identifier: "root-tab-bar").firstMatch
        XCTAssertFalse(bar.isHittable)
        app.buttons["聊天配色"].tap()
        XCTAssertTrue(app.buttons["焦糖玫瑰"].waitForExistence(timeout: 3))
        app.buttons["焦糖玫瑰"].tap()
        XCTAssertFalse(app.staticTexts["鼠尾草"].exists)
        app.buttons["返回聊天设置"].tap()
        app.buttons["聊天字体"].tap()
        XCTAssertTrue(app.buttons["Noto 宋体"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["霞鹜文楷"].exists)
        app.buttons["Noto 宋体"].tap()
        app.buttons["苹方 · 常规"].tap()
        app.buttons["返回聊天设置"].tap()
        app.buttons["关闭聊天设置"].tap()
        XCTAssertTrue(app.textFields["chat-composer"].waitForExistence(timeout: 3))
        XCTAssertTrue(bar.isHittable)
        XCTAssertTrue(app.buttons["复制消息"].firstMatch.isHittable)
    }
    func testLongPressKeepsMessageInPlaceAndCopies() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-scroll-control"]
        app.launch()
        let message = app.staticTexts["这是最新一条回复。"]
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        let originalY = message.frame.minY
        message.press(forDuration: 0.7)
        let copy = app.buttons["message-action-copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: 3))
        XCTAssertLessThan(abs(message.frame.minY - originalY), 3)
        copy.tap()
        XCTAssertTrue(copy.waitForNonExistence(timeout: 3))
        XCTAssertLessThan(abs(message.frame.minY - originalY), 3)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "long-press-dismissed-stable"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testSwipeOpensDeleteActionAndCancellationKeepsMessage() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-chat-quality"]
        app.launch()
        let input = app.textFields["chat-composer"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        let message = app.staticTexts["这条是预览消息。可以向左划，试试操作菜单；选“引用回复”会把原句放进输入框。"]
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        message.swipeLeft()
        let delete = app.buttons["message-action-delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 3))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "chat-swipe-actions-with-delete"
        attachment.lifetime = .keepAlways
        add(attachment)
        delete.tap()
        XCTAssertTrue(app.buttons["删除消息"].waitForExistence(timeout: 3))
        app.buttons["取消"].tap()
        XCTAssertTrue(message.exists)
    }

    func testQuoteSelectionOpensSheetWithoutSendingChat() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-scroll-control"]
        app.launch()
        let message = app.staticTexts["这是最新一条回复。"]
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        message.press(forDuration: 0.7)
        let action = app.buttons["message-action-save-quote"]
        XCTAssertTrue(action.waitForExistence(timeout: 3))
        action.tap()
        XCTAssertTrue(app.buttons["收下"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.textFields["哪里像柯？可以留空"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "app-quote-save"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.buttons["取消"].tap()
        XCTAssertTrue(app.textFields["chat-composer"].waitForExistence(timeout: 3))
    }

    func testDateSearchPreservesTimeAndReturnsToMatchingMessage() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-scroll-control"]
        app.launch()
        XCTAssertTrue(app.buttons["打开聊天设置"].waitForExistence(timeout: 5))
        app.buttons["打开聊天设置"].tap()
        app.buttons["按日期查找"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "chat-date-picker").firstMatch.waitForExistence(timeout: 3))
        let result = app.buttons.containing(.staticText, identifier: "这是最新一条回复。").firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 3))
        result.tap()
        XCTAssertTrue(app.buttons["打开聊天设置"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["这是最新一条回复。"].exists)
    }

}
