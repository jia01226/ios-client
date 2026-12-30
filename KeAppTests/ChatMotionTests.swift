import XCTest
@testable import KeApp

final class ChatMotionTests: XCTestCase {
    func testEditOnlySelectedText() throws {
        let draft = "🌙 我今天真的特别特别想你。明天见！"
        let range = try XCTUnwrap(draft.range(of: "真的特别特别想你"))
        let edit = ChatDraftEdit(draft, selection: NSRange(range, in: draft))
        let result = try XCTUnwrap(edit.applying(1, to: draft))
        XCTAssertEqual(result.before, draft)
        XCTAssertEqual(result.after, "🌙 我今天好想你。明天见！")
    }

    func testDraftChangesInvalidateSelection() {
        let draft = "今晚的星星"
        let edit = ChatDraftEdit(draft)
        XCTAssertNil(edit.applying(0, to: draft + "呢"))
        XCTAssertNil(edit.applying(3, to: draft))
        XCTAssertNil(ChatDraftEdit("https://example.org").applying(2, to: "https://example.org"))
        XCTAssertNil(ChatDraftEdit(draft, selection: .init(location: 98, length: 10)).applying(0, to: draft))
    }

    func testNoteOnlyUsesUserVisibleFields() {
        var m = Message(id: "t1", sender: .ke, text: "正文", time: Date(), thoughtSummaryRaw: "HIDDEN")
        XCTAssertNil(ChatMotion.note(m))
        m.thoughtNote = "  小心思  "
        XCTAssertEqual(ChatMotion.note(m), "小心思")
        m.thoughtSummary = "翻译"
        XCTAssertEqual(ChatMotion.note(m), "翻译\n小心思")
    }

    @MainActor
    func testFoldChangesHeightKeyWithoutChangingTimelineIdentity() throws {
        let cache = ChatTimelineItemsCache()
        var message = Message(id: "t1", sender: .ke, text: "正文", time: Date(), thoughtNote: "第一段")
        func rows(_ expanded: String?) -> [ChatTimelineItem] {
            cache.items(messages: [message], highlightedMessageID: nil, quotedIDs: [], pinnedIDs: [],
                        revealCounts: nil, expandedThought: expanded, visibleSegmentCount: { _ in nil })
        }
        let before = rows(nil)
        let opened = rows("t1")
        XCTAssertEqual(opened.map(\.id), before.map(\.id))
        XCTAssertNotEqual(opened, before)
        XCTAssertEqual(opened.compactMap(\.inlineThought), ["第一段"])
        message.thoughtNote = "第二段"
        XCTAssertEqual(rows("t1").compactMap(\.inlineThought), ["第二段"])
        XCTAssertTrue(rows(nil).compactMap(\.inlineThought).isEmpty)
    }
}
