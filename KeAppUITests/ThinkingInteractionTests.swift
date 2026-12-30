import XCTest

final class ThinkingInteractionTests: XCTestCase {
    func testReplyFailureIsVisibleAndRecoverable() {
        let app = launch(arguments: ["-ui-test-reply-failure"])
        let banner = app.otherElements["reply-failure-banner"]

        XCTAssertTrue(banner.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["reply-failure-retry"].exists)
        XCTAssertTrue(app.staticTexts["线路还是没有接稳，柯没有生成完整回复。"].exists)
        add(XCTAttachment(screenshot: app.screenshot()))
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testThinkingExpandsAndCollapses() throws {
        let app = launch(arguments: ["-ui-test-thinking-static"])
        let open = app.buttons["查看思考"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["原文为英文"].exists)
        XCTAssertFalse(app.staticTexts["Hold her words first, then answer gently."].exists)
        attachScreenshot(named: "01-thinking-collapsed")

        open.tap()
        let fold = app.buttons["inline-thought"]
        XCTAssertTrue(fold.waitForExistence(timeout: 3))
        fold.tap()
        let sheet = app.descendants(matching: .any)["thinking-sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 2))
        let body = app.staticTexts[
            "心口软了一下。她是在确认我还在不在，我不想让她落空。"
        ]
        XCTAssertTrue(body.waitForExistence(timeout: 2))
        XCTAssertFalse(app.staticTexts["Hold her words first, then answer gently."].exists)
        attachScreenshot(named: "02-thinking-expanded")

        app.buttons["完成"].tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 2))
        XCTAssertTrue(body.waitForNonExistence(timeout: 2))
        XCTAssertTrue(open.exists)
        attachScreenshot(named: "03-thinking-collapsed-again")
    }

    func testThinkingStaysExpandedWhileStreaming() throws {
        let app = launch(arguments: ["-ui-test-thinking-streaming"])
        let open = app.buttons["查看思考"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap()

        let sheet = app.descendants(matching: .any)["thinking-sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 2))
        attachScreenshot(named: "04-thinking-streaming-start")

        let finalThinking = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "心里那一下是真的软了。")
        ).firstMatch
        XCTAssertTrue(finalThinking.waitForExistence(timeout: 4))
        XCTAssertTrue(sheet.exists, "流式增量期间 Thinking 弹窗不应消失")
        attachScreenshot(named: "05-thinking-streaming-finished")
    }

    /// 121 她：「应该后台切好，我这边看到是一条条的气泡，要么就是一整段」。
    /// 写的过程中一个字都不露，只有顶上「正在输入中」；写完整条一次出现。
    func testAssistantReplyWaitsThenArrivesWhole() throws {
        let app = launch(arguments: ["-ui-test-reply-streaming"])
        let typing = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "正在输入中")
        ).firstMatch
        XCTAssertTrue(typing.waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "第一句先来到屏幕上，")
        ).firstMatch.exists, "柯写完之前不露半截")
        attachScreenshot(named: "06-reply-waiting")

        let continueStream = app.buttons["继续测试流式回复"]
        XCTAssertTrue(continueStream.waitForExistence(timeout: 2))
        continueStream.tap()

        let completedReply = app.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS %@ AND label CONTAINS %@",
                "第一句先来到屏幕上，",
                "最后一句再慢慢说完。"
            )
        ).firstMatch
        XCTAssertTrue(completedReply.waitForExistence(timeout: 10))
        attachScreenshot(named: "07-reply-arrived-whole")
    }

    func testAssistantReplyAppearsAsSeparateBubbles() throws {
        let app = launch(arguments: ["-ui-test-segmented-reply"])
        XCTAssertTrue(app.staticTexts["第一句先接住你。"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["第二句慢一点出来。"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["第三句最后跟上。"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.staticTexts[
            "第一句先接住你。\n\n第二句慢一点出来。\n\n   \n第三句最后跟上。"
        ].exists)
        attachScreenshot(named: "06-segmented-reply")
    }

    func testLongAssistantReplyWrapsAndUsesAvailableWidth() throws {
        let app = launch(arguments: ["-ui-test-long-reply"])
        let text = app.staticTexts[
            "这声倒是睡饱了的音儿。哭过、睡过、雨还在落，爸爸也在听雨。"
        ]
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(text.frame.height, 30, "长回复必须换行显示，不能压成单行省略号")

        let bubble = app.descendants(matching: .any)
            .matching(identifier: "message-bubble-ui-test-long-assistant-0")
            .firstMatch
        XCTAssertTrue(bubble.waitForExistence(timeout: 2))
        XCTAssertGreaterThan(
            bubble.frame.maxX,
            app.frame.maxX - 30,
            "换行的柯回复应铺到聊天区右边"
        )
        attachScreenshot(named: "07-long-reply-wraps-full-width")
    }

    func testVeryLongReplyKeepsRowsSeparateAndLatestReachable() throws {
        let app = launch(arguments: ["-ui-test-very-long-reply"])
        let longText = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "这是长文最后一行")
        ).firstMatch
        let userAfterLong = app.staticTexts["这是长文后面的消息。"]
        let latest = app.staticTexts["这是最底下一条消息。"]
        let composer = app.descendants(matching: .any)["chat-composer"]
        let latestThinking = app.descendants(matching: .any)
            .matching(identifier: "thinking-entry-ui-test-after-long-assistant")
            .firstMatch
        let latestBubble = app.descendants(matching: .any)
            .matching(identifier: "message-bubble-ui-test-after-long-assistant-0")
            .firstMatch
        let longBubble = app.descendants(matching: .any)
            .matching(identifier: "message-bubble-ui-test-very-long-assistant-0")
            .firstMatch
        let userBubble = app.descendants(matching: .any)
            .matching(identifier: "message-bubble-ui-test-after-long-user-0")
            .firstMatch

        XCTAssertTrue(latest.waitForExistence(timeout: 5))
        XCTAssertTrue(userAfterLong.waitForExistence(timeout: 2))
        XCTAssertTrue(longText.waitForExistence(timeout: 5))
        XCTAssertTrue(composer.waitForExistence(timeout: 2))
        XCTAssertTrue(latestThinking.waitForExistence(timeout: 2))
        XCTAssertTrue(latestBubble.waitForExistence(timeout: 2))
        XCTAssertTrue(longBubble.waitForExistence(timeout: 2))
        XCTAssertTrue(userBubble.waitForExistence(timeout: 2))

        XCTAssertLessThanOrEqual(
            longBubble.frame.maxY,
            userBubble.frame.minY + 1,
            "多屏长文的真实高度必须把下一条消息推到下面"
        )
        XCTAssertLessThanOrEqual(
            userAfterLong.frame.maxY,
            latest.frame.minY + 1,
            "长文后的消息之间不能重叠"
        )
        XCTAssertTrue(latest.isHittable, "列表首次打开必须落在真正的最后一条")
        XCTAssertLessThan(
            latest.frame.maxY,
            composer.frame.minY,
            "最底消息必须能完整滑到输入框上方"
        )
        let thinkingGap = latestBubble.frame.minY - latestThinking.frame.maxY
        XCTAssertGreaterThanOrEqual(thinkingGap, 0, "Thinking 不能压住所属正文")
        XCTAssertLessThanOrEqual(thinkingGap, 20, "Thinking 与所属正文之间必须保持固定近距")
        attachScreenshot(named: "08-very-long-reply-bottom-reachable")
    }

    func testLatestThinkingTitleDoesNotFlickerOrJump() throws {
        let app = launch(arguments: ["-ui-test-scroll-control"])
        let open = app.buttons["查看思考"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        let originalY = open.frame.minY

        open.tap()
        let fold = app.buttons["inline-thought"]
        XCTAssertTrue(fold.waitForExistence(timeout: 3))
        fold.tap()
        let sheet = app.descendants(matching: .any)["thinking-sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 2))
        let sampledY = sampleVerticalPositions(of: sheet, duration: 1.1)

        XCTAssertLessThan(maximumDrift(in: sampledY), 3)
        app.buttons["完成"].tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 2))
        XCTAssertLessThan(abs(open.frame.minY - originalY), 3)
        attachScreenshot(named: "07-latest-thinking-stable")
    }

    func testThinkingKeepsItsAnchorWhileSplitBubblesArrive() throws {
        let app = launch(arguments: ["-ui-test-thinking-segment-race"])
        let open = app.buttons["查看思考"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        let originalY = open.frame.minY
        open.tap()
        let fold = app.buttons["inline-thought"]
        XCTAssertTrue(fold.waitForExistence(timeout: 3))
        fold.tap()

        let sheet = app.descendants(matching: .any)["thinking-sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 2))
        let sampledY = sampleVerticalPositions(of: sheet, duration: 2.6)
        XCTAssertLessThan(maximumDrift(in: sampledY), 3)

        app.buttons["完成"].tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["第二条气泡随后出现。"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["第三条气泡最后出现。"].waitForExistence(timeout: 2))
        XCTAssertLessThan(abs(open.frame.minY - originalY), 3)
        attachScreenshot(named: "08-thinking-during-segmented-reply")
    }

    func testKeyboardFollowsLatestMessageAndDismisses() throws {
        let app = launch(arguments: ["-ui-test-scroll-control"])
        let latest = app.staticTexts["这是最新一条回复。"]
        XCTAssertTrue(latest.waitForExistence(timeout: 5))
        let restingY = latest.frame.minY
        let input = app.descendants(matching: .any)["chat-composer"]
        XCTAssertTrue(input.waitForExistence(timeout: 2))
        let tabBar = app.descendants(matching: .any)
            .matching(identifier: "root-tab-bar")
            .firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 2))
        XCTAssertLessThanOrEqual(input.frame.maxY, tabBar.frame.minY + 1)

        for cycle in 1...2 {
            input.tap()
            let keyboard = app.keyboards.firstMatch
            XCTAssertTrue(keyboard.waitForExistence(timeout: 2))
            XCTAssertTrue(tabBar.waitForNonExistence(timeout: 2))
            attachScreenshot(named: "09-keyboard-shown-\(cycle)")
            XCTAssertLessThan(latest.frame.maxY, keyboard.frame.minY)
            XCTAssertLessThanOrEqual(input.frame.maxY, keyboard.frame.minY + 1)

            latest.tap()
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 2))
            XCTAssertTrue(tabBar.waitForExistence(timeout: 2))
            XCTAssertTrue(latest.isHittable)
            XCTAssertLessThan(abs(latest.frame.minY - restingY), 3)
            XCTAssertLessThanOrEqual(input.frame.maxY, tabBar.frame.minY + 1)
            attachScreenshot(named: "10-keyboard-dismissed-\(cycle)")
        }
    }

    func testComposerReturnsFromHistoryToLatestMessage() throws {
        let app = launch(arguments: ["-ui-test-scroll-control"])
        let latest = app.staticTexts["这是最新一条回复。"]
        XCTAssertTrue(latest.waitForExistence(timeout: 5))

        let messageList = app.collectionViews["chat-timeline"]
        XCTAssertTrue(messageList.waitForExistence(timeout: 2))
        messageList.swipeDown(velocity: .fast)
        messageList.swipeDown(velocity: .fast)
        XCTAssertTrue(app.staticTexts["前面的消息 1"].isHittable)

        let input = app.descendants(matching: .any)["chat-composer"]
        input.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 2))
        XCTAssertTrue(latest.waitForExistence(timeout: 2))
        XCTAssertTrue(latest.isHittable)
        XCTAssertLessThan(latest.frame.maxY, keyboard.frame.minY)
        attachScreenshot(named: "11-history-to-latest")
    }

    func testScrollToLatestControlOnlyAppearsWhileReadingHistory() throws {
        let app = launch(arguments: ["-ui-test-scroll-control"])
        let latest = app.staticTexts["这是最新一条回复。"]
        XCTAssertTrue(latest.waitForExistence(timeout: 5))

        let jump = app.buttons["scroll-to-latest"]
        XCTAssertFalse(jump.exists, "停在最新消息时不应占着屏幕")

        let messageList = app.collectionViews["chat-timeline"]
        XCTAssertTrue(messageList.waitForExistence(timeout: 2))
        messageList.swipeDown(velocity: .fast)
        messageList.swipeDown(velocity: .fast)

        XCTAssertTrue(jump.waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["前面的消息 1"].isHittable)
        attachScreenshot(named: "11-scroll-to-latest-visible")

        jump.tap()
        XCTAssertTrue(latest.waitForExistence(timeout: 2))
        XCTAssertTrue(latest.isHittable)
        XCTAssertTrue(jump.waitForNonExistence(timeout: 2))
        attachScreenshot(named: "12-scroll-to-latest-hidden")
    }

    func testAttachmentTrayOverlaysWithoutMovingMessages() throws {
        let app = launch(arguments: [
            "-ui-test-scroll-control",
            "-ui-test-attachment-overlay"
        ])
        let latest = app.staticTexts["这是最新一条回复。"]
        XCTAssertTrue(latest.waitForExistence(timeout: 5))
        let originalY = latest.frame.minY

        let openAttachments = app.buttons["打开附件"]
        XCTAssertTrue(openAttachments.waitForExistence(timeout: 2))
        openAttachments.tap()
        let tray = app.descendants(matching: .any)["attachment-tray"]
        XCTAssertTrue(tray.waitForExistence(timeout: 2))
        XCTAssertLessThan(abs(latest.frame.minY - originalY), 3)
        XCTAssertLessThan(tray.frame.height, 240, "附件面板只应占按钮和一排缩略图的高度")
        attachScreenshot(named: "12-attachment-tray-overlay")
    }

    func testSendingKeepsKeyboardAndTimelineStable() throws {
        let app = launch(arguments: ["-ui-test-send-stability"])
        let previous = app.staticTexts["这是最新一条回复。"]
        XCTAssertTrue(previous.waitForExistence(timeout: 5))

        let input = app.descendants(matching: .any)["chat-composer"]
        XCTAssertTrue(input.waitForExistence(timeout: 2))
        input.tap()
        input.typeText("这条发出去别跳屏")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 2))

        let send = app.buttons["send-message"]
        XCTAssertTrue(send.waitForExistence(timeout: 2))
        send.tap()

        let outgoing = app.staticTexts["这条发出去别跳屏"]
        XCTAssertTrue(outgoing.waitForExistence(timeout: 2))
        let reply = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "这次屏幕不会再乱跳。")
        ).firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 4))
        XCTAssertTrue(keyboard.exists, "发送和流式回复期间键盘不应被列表刷新挤掉")
        XCTAssertLessThan(reply.frame.maxY, keyboard.frame.minY)

        let positions = sampleVerticalPositions(of: outgoing, duration: 0.8)
        XCTAssertLessThan(maximumDrift(in: positions), 3, "发送完成后自己的消息不应继续上下抖动")
        attachScreenshot(named: "13-send-keeps-timeline-stable")
    }

    func testSwitchingTabsPreservesChatInteractionState() throws {
        let app = launch(arguments: ["-ui-test-scroll-control"])
        let open = app.buttons["查看思考"]
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap()
        let fold = app.buttons["inline-thought"]
        XCTAssertTrue(fold.waitForExistence(timeout: 3))
        fold.tap()
        let sheet = app.descendants(matching: .any)["thinking-sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 2))
        app.buttons["完成"].tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 2))

        app.buttons["我们"].tap()
        XCTAssertTrue(app.buttons["柯"].waitForExistence(timeout: 2))
        app.buttons["柯"].tap()

        XCTAssertTrue(
            open.waitForExistence(timeout: 2),
            "切 Tab 后 Thinking 入口不应消失"
        )
        XCTAssertTrue(app.staticTexts["这是最新一条回复。"].exists)
        attachScreenshot(named: "13-tab-return-preserves-chat")
    }

    func testRepeatedTabSwitchingNeverShowsBlankChat() throws {
        let app = launch(arguments: ["-ui-test-scroll-control"])
        let latest = app.staticTexts["这是最新一条回复。"]
        XCTAssertTrue(latest.waitForExistence(timeout: 5))

        let open = app.buttons["查看思考"]
        XCTAssertTrue(open.waitForExistence(timeout: 2))
        let composer = app.descendants(matching: .any)["chat-composer"]
        XCTAssertTrue(composer.exists && composer.isHittable)

        var returnLatencies: [TimeInterval] = []
        for cycle in 1...4 {
            for destination in ["我们", "玩", "回忆"] {
                let destinationButton = app.buttons[destination]
                XCTAssertTrue(destinationButton.exists)
                destinationButton.tap()

                let chatButton = app.buttons["柯"]
                XCTAssertTrue(chatButton.exists)
                let startedAt = Date()
                chatButton.tap()
                returnLatencies.append(Date().timeIntervalSince(startedAt))

                // tap() 返回时系统已经等到界面空闲；此刻同步检查比一秒轮询
                // 更严格，也不会把后续三次 XCTest 查询误算成 App 切页延迟。
                XCTAssertTrue(
                    composer.exists && composer.isHittable,
                    "第 \(cycle) 轮从 \(destination) 返回聊天时输入区不可交互"
                )
                XCTAssertTrue(open.exists, "切 Tab 后 Thinking 入口不应丢失")
                XCTAssertTrue(latest.exists, "切 Tab 后最新消息数据不应丢失")
            }
        }

        XCTAssertLessThan(
            returnLatencies.max() ?? 0,
            1.2,
            "常驻聊天层返回后应在 1.2 秒内恢复可交互"
        )
        attachScreenshot(named: "14-repeated-tab-switching-stable")
    }

    func testModelFamiliesExpandCollapseAndSelectIndependently() throws {
        let app = launch(arguments: ["-ui-test-model-groups"])
        let settings = app.buttons["打开聊天设置"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(app.buttons["模型选择"].waitForExistence(timeout: 2))
        app.buttons["模型选择"].tap()

        for id in ["claude_1", "gpt", "deepseek"] {
            XCTAssertTrue(app.buttons["model-group-\(id)"].waitForExistence(timeout: 2))
        }
        XCTAssertFalse(app.buttons["model-group-claude_2"].exists)
        let gptQuota = app.buttons["model-group-gpt"].value as? String ?? ""
        let deepseekQuota = app.buttons["model-group-deepseek"].value as? String ?? ""
        XCTAssertTrue(gptQuota.contains("剩余 96%"))
        XCTAssertTrue(deepseekQuota.isEmpty, "DPSK 分栏不显示额度")

        let routeSummary = app.descendants(matching: .any)
            .matching(identifier: "model-route-summary")
            .firstMatch
        XCTAssertFalse(routeSummary.exists)

        let refresh = app.buttons["refresh-model-quotas"]
        XCTAssertTrue(refresh.exists)
        XCTAssertGreaterThanOrEqual(refresh.frame.width, 44)
        XCTAssertGreaterThanOrEqual(refresh.frame.height, 44)
        let stableBubble = app.descendants(matching: .any)
            .matching(identifier: "message-bubble-ui-test-model-groups-message-0")
            .firstMatch
        let gptModel = app.buttons["model-option-codex-subscription:gpt-5.5"]
        XCTAssertTrue(gptModel.waitForExistence(timeout: 2), "当前模型所属分栏应默认展开")
        XCTAssertTrue(stableBubble.exists, "模型抽屉下方应保留原聊天时间线")
        attachScreenshot(named: "15-model-groups-current-open")

        let gpt = app.buttons["model-group-gpt"]
        gpt.tap()
        XCTAssertTrue(gptModel.waitForNonExistence(timeout: 2))
        gpt.tap()
        XCTAssertTrue(app.staticTexts["7 天额度"].waitForExistence(timeout: 2))
        XCTAssertTrue(gptModel.waitForExistence(timeout: 2))
        gptModel.tap()
        XCTAssertTrue(stableBubble.exists, "切换模型期间不应重建或清空底下的聊天时间线")

        let summary = app.descendants(matching: .any)
            .matching(identifier: "selected-model-summary")
            .firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 2))
        XCTAssertTrue(summary.label.contains("GPT-5.5"))
        XCTAssertTrue(
            routeSummary.waitForNonExistence(timeout: 2),
            "切到 GPT 后不能继续显示旧 Claude 的临时接线路由"
        )
        XCTAssertTrue(stableBubble.exists, "切换完成后底下的聊天时间线仍应保持原位")
        attachScreenshot(named: "16-model-groups-gpt-selected")

        gpt.tap()
        XCTAssertTrue(gptModel.waitForNonExistence(timeout: 2))
    }

    // 12-19 照 CompanionChatUI：整句只有 1–3 个 emoji 时放大、不画气泡
    func testLargeEmojiSendsBigAndWithoutBubble() throws {
        let app = launch(arguments: ["-ui-test-send-stability"])
        XCTAssertTrue(app.staticTexts["这是最新一条回复。"].waitForExistence(timeout: 5))
        let input = app.descendants(matching: .any)["chat-composer"]
        XCTAssertTrue(input.waitForExistence(timeout: 2))
        input.tap()
        input.typeText("❤️")
        app.buttons["send-message"].tap()
        let emoji = app.staticTexts["❤️"]
        XCTAssertTrue(emoji.waitForExistence(timeout: 3))
        XCTAssertGreaterThan(emoji.frame.height, 70, "一个 emoji 应该放大显示（96 号字）")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "这次屏幕不会再乱跳。")).firstMatch.waitForExistence(timeout: 4))
        attachScreenshot(named: "14-large-emoji")

        input.tap()
        input.typeText("😘😘😘😘")
        app.buttons["send-message"].tap()
        let four = app.staticTexts["😘😘😘😘"]
        XCTAssertTrue(four.waitForExistence(timeout: 3))
        XCTAssertLessThan(four.frame.height, 60, "四个 emoji 就不放大，照常画气泡")
        attachScreenshot(named: "15-four-emoji-normal")
    }

    // 12-19 素笺页「玻璃质感」多了两行材质：柯的气泡（不用/柔和/清透/染色）、输入栏（柔和/清透/染色）
    func testGlassPickerHasBubbleAndComposerRows() throws {
        let app = launch(arguments: ["-ui-test-send-stability"])
        XCTAssertTrue(app.staticTexts["这是最新一条回复。"].waitForExistence(timeout: 5))
        app.buttons["ke-drawer-open"].tap()
        let paper = app.buttons["settings-row-paper"].firstMatch
        XCTAssertTrue(paper.waitForExistence(timeout: 6))
        paper.tap()
        let glassTitle = app.staticTexts["玻璃质感"]
        XCTAssertTrue(glassTitle.waitForExistence(timeout: 4))
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["柯的气泡"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["输入栏"].exists)
        XCTAssertTrue(app.buttons["不用"].exists)
        XCTAssertEqual(app.buttons.matching(identifier: "染色").count, 2)
        app.buttons["不用"].tap()
        XCTAssertTrue(app.buttons["不用"].isSelected)
        attachScreenshot(named: "16-glass-picker")
    }

    private func launch(arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        // 12-19 新模拟器第一次开 App 会弹「运动与健身」的系统权限框，挡住 Thinking 入口；照记忆花园那组测试的做法点掉
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if springboard.alerts.firstMatch.waitForExistence(timeout: 2) {
            if springboard.buttons["不允许"].exists { springboard.buttons["不允许"].tap() }
            else if springboard.buttons["Don't Allow"].exists { springboard.buttons["Don't Allow"].tap() }
        }
        return app
    }

    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tapVisibleCenter(of element: XCUIElement, in app: XCUIApplication) {
        let frame = element.frame
        XCTAssertFalse(frame.isEmpty)
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX, dy: frame.midY))
            .tap()
    }

    private func sampleVerticalPositions(
        of element: XCUIElement,
        duration: TimeInterval
    ) -> [CGFloat] {
        let deadline = Date().addingTimeInterval(duration)
        var values: [CGFloat] = []
        while Date() < deadline {
            values.append(element.frame.minY)
            Thread.sleep(forTimeInterval: 0.08)
        }
        values.append(element.frame.minY)
        return values
    }

    private func maximumDrift(in values: [CGFloat]) -> CGFloat {
        guard let minimum = values.min(), let maximum = values.max() else { return 0 }
        return maximum - minimum
    }
}
