import XCTest

final class ChatMotionUITests: XCTestCase {
    private func launch() throws -> XCUIApplication {
        continueAfterFailure = false
        try XCTSkipUnless(Bundle(for: Self.self).bundleIdentifier?.contains(".motionlab.") == true, "仅限离线包")
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-app.skin", "day"]
        app.launch()
        try XCTSkipUnless(app.staticTexts["离线测试"].waitForExistence(timeout: 3) || app.buttons["chat-header-test1"].label.contains("离线测试"), "仅限离线动效包")
        return app
    }

    func testInlineFoldAndModel() throws {
        let app = try launch()
        let first = app.buttons["thinking-entry-lab-4"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap()
        let note = app.buttons["inline-thought"]
        XCTAssertTrue(note.waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["给你。花放在月亮左边了。"].exists)
        first.tap()
        XCTAssertTrue(note.waitForNonExistence(timeout: 3))
        app.buttons["chat-header-test1"].tap()
        let pick = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'motion-model-codex'")).firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 4))
        pick.tap()
        XCTAssertTrue(pick.waitForNonExistence(timeout: 4))
        app.buttons["chat-header-test1"].tap()
        XCTAssertTrue(pick.waitForExistence(timeout: 4))
        XCTAssertTrue(pick.isSelected)
    }

    func testSelectWordInComposer() throws {
        let app = try launch()
        let field = app.descendants(matching: .any)["chat-composer"]
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        field.tap()
        field.typeText("Hello moonlight")
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.33, dy: 0.5)).doubleTap()
        let rewrite = app.buttons["motion-edit-0"]
        XCTAssertTrue(rewrite.waitForExistence(timeout: 4))
        rewrite.tap()
        let undo = app.buttons["motion-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 4))
        XCTAssertEqual(field.value as? String, "Hello moonlight。")
        undo.tap()
        XCTAssertEqual(field.value as? String, "Hello moonlight")
    }

    func testDraftUndoPhotoAndVoice() throws {
        let app = try launch()
        let plus = app.buttons["打开附件"]
        XCTAssertTrue(plus.waitForExistence(timeout: 4))
        plus.tap()
        app.buttons["motion-edit"].tap()
        app.buttons["motion-edit-2"].tap()
        let undo = app.buttons["motion-undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        undo.tap()
        let field = app.descendants(matching: .any)["chat-composer"]
        XCTAssertEqual(field.value as? String, "我今天真的特别特别想你。")
        plus.tap()
        app.buttons["motion-paint"].tap()
        let send = app.buttons["send-message"]
        XCTAssertTrue(send.waitForExistence(timeout: 3))
        send.tap()
        XCTAssertTrue(app.buttons["打开图片 昴星团"].waitForExistence(timeout: 5))
        app.buttons["语音通话"].tap()
        let talk = app.descendants(matching: .any)["motion-talk"]
        XCTAssertTrue(talk.waitForExistence(timeout: 3))
        talk.press(forDuration: 1.2)
        XCTAssertTrue(app.staticTexts["我在。你慢慢说。"].waitForExistence(timeout: 5))
        app.buttons["挂断"].tap()
        XCTAssertTrue(talk.waitForNonExistence(timeout: 3))
    }
}
