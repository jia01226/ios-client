import XCTest
@testable import KeApp

final class LibraryIndexTests: XCTestCase {
    private func flower(_ title: String, body: String = "", category: String = "未分类",
                        group: String? = nil, written: String? = nil, occurred: String? = nil,
                        draft: Bool = false, certainty: String = "") throws -> MemoryFlower {
        var json: [String: Any] = [
            "id": UUID().uuidString, "title": title, "body": body, "category": category,
            "author": "test", "state": "bloom", "draft": draft, "certainty": certainty
        ]
        json["group"] = group
        json["written_at"] = written
        json["occurred_at"] = occurred
        return try JSONDecoder().decode(MemoryFlower.self, from: JSONSerialization.data(withJSONObject: json))
    }

    func testSeparateRecordingAndOccurrenceAndRollOverMoreThanOnce() throws {
        let original = try flower("班表", body: "🗓 初版\r\n01-01 后来：修订\n01-01 后来：复核\n12-31 后来：再版\n01-02 后来：终版",
                                  written: "1999-12-31T23:59:59Z", occurred: "1998-05-01 16:00")
        let card = try XCTUnwrap(LibraryIndex.build([original]).first)
        XCTAssertEqual(card.flower, original)
        XCTAssertEqual(card.layer, .state)
        XCTAssertEqual(card.pieces.map(\.id), Array(0...4))
        XCTAssertEqual(card.pieces.map(\.text), ["🗓 初版", "修订", "复核", "再版", "终版"])
        XCTAssertEqual(card.pieces.map(\.day), ["1999-12-31", "2000-01-01", "2000-01-01", "2000-12-31", "2001-01-02"])
        XCTAssertEqual(card.latest, "2001-01-02")
        XCTAssertEqual(card.eventDay, "1998-05-01")
    }

    func testMalformedMarkersPreserveTextAndDoNotAdvanceDates() throws {
        let body = "行中 04-19 后来：不切\n02-29 后来：无效\n09-31 后来：不存在\n11-11 后来："
        let original = try flower("记录", body: body, written: "1900-01-01", occurred: "1900-02-29")
        let leap = try flower("记录", body: "首段\n02-29 后来：新段", written: "2000-01-01")
        let cards = LibraryIndex.build([original, leap])
        XCTAssertEqual(cards[0].pieces.map(\.text), [body])
        XCTAssertEqual(cards[0].latest, "1900-01-01")
        XCTAssertEqual(cards[0].eventDay, "")
        XCTAssertEqual(cards[1].latest, "2000-02-29")
    }

    func testMissingDatesDoNotInventEventOrWritingYear() throws {
        let a = try flower("排班", body: "草案\n04-19 后来：修订", occurred: "2001-01-01")
        let b = try flower("工作", written: "2001-13-18")
        let cards = LibraryIndex.build([a, b])
        XCTAssertEqual(cards[0].pieces.map(\.day), ["", ""])
        XCTAssertEqual(cards[0].eventDay, "2001-01-01")
        XCTAssertEqual(cards[1].latest, "")
        XCTAssertEqual(cards[1].eventDay, "")
    }

    func testAllInputsSurviveIncludingUnclearAndDraftRecords() throws {
        let a = try flower("未归类")
        let b = try flower("用药", draft: true)
        let c = try flower("约定", certainty: "未核实")
        let source = [a, b, a, c]
        let cards = LibraryIndex.build(source)
        XCTAssertEqual(cards.map(\.flower), source)
        XCTAssertTrue(cards.allSatisfy { $0.layer == .hold && $0.subject == .unfiled && $0.files.isEmpty })
    }

    func testSingleSubjectWithMultipleIndependentShortcuts() throws {
        let sample = try [
            flower("药单", body: "原记录\n01-01 后来：已停药", written: "1999-12-31"),
            flower("复诊经过", group: "身体和药"),
            flower("值班安排"),
            flower("约定", body: "周年纪念日"),
            flower("家庭关系"),
            flower("口味")
        ]
        let cards = LibraryIndex.build(sample)
        XCTAssertEqual(cards.map(\.subject), [.health, .health, .daily, .together, .story, .taste])
        XCTAssertEqual(cards.map(\.layer), [.state, .event, .state, .state, .fixed, .state])
        XCTAssertEqual(cards.map(\.files), [[.medicine, .health], [.health], [.shifts], [.promises, .dates], [], [.likes]])
        XCTAssertEqual(cards[0].pieces.last?.text, "已停药")
        XCTAssertNil(cards[0].preference)
    }

    func testBiographyAndPermanentBoundariesAreDistinctFromIncidents() throws {
        let input = try [flower("身高"), flower("家庭成员"), flower("相处边界"),
                         flower("那次谈到边界"), flower("今天去跑步")]
        let cards = LibraryIndex.build(input)
        XCTAssertEqual(cards.map(\.layer), [.fixed, .fixed, .fixed, .event, .event])
        XCTAssertEqual(cards.map(\.subject), [.health, .story, .together, .together, .health])
    }

    func testPreferenceDurationFollowsEvidenceNotTheRecordingDate() throws {
        let sample = try [
            flower("口味", body: "一直喜欢清淡。", written: "2000-01-01"),
            flower("口味", body: "一直喜欢清淡。\n03-15 后来：最近想试试新口味。", written: "2000-01-01"),
            flower("口味", body: "好像喜欢清淡。", written: "2000-01-01"),
            flower("旅行", body: "没有答应，只是建议。")
        ]
        let cards = LibraryIndex.build(sample)
        XCTAssertEqual(cards.map(\.preference), ["长期", "最近", "待确认", nil])
        XCTAssertFalse(cards[3].files.contains(.promises))
    }
}
