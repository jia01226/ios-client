import XCTest
@testable import KeApp

final class LibraryTraceTests: XCTestCase {
    // 所有输入皆为合成的语法样例，日期不取自花园。
    private func sample(_ body: String, id: String = "example", title: String = "示例",
                        event: String = "", day: String = "2044-04-21", layer: LibraryLayer = .state,
                        draft: Bool = false, state: String = "bloom", extra: String? = nil) throws -> LibraryCard {
        let raw: [String: Any] = ["id": id, "title": title, "body": body, "state": state, "draft": draft, "author": "test"]
        let data = try JSONSerialization.data(withJSONObject: raw)
        let f = try JSONDecoder().decode(MemoryFlower.self, from: data)
        var pieces = [LibraryPiece(id: 0, day: day, text: body)]
        if let extra { pieces.append(LibraryPiece(id: 1, day: "2044-05-12", text: extra)) }
        return LibraryCard(flower: f, layer: layer, subject: .story, pieces: pieces, latest: pieces.last?.day ?? "",
                           eventDay: event, files: [], preference: nil)
    }

    private func points(_ cards: [LibraryCard], _ topic: String = "eating") throws -> [LibraryPoint] {
        try XCTUnwrap(LibraryTraces.build(cards).first { $0.id == topic }).points
    }

    func testOneSharedVerbCanDescribeTwoDifferentDays() throws {
        let text = "3月6日午餐后，8日晚餐后，都有催吐行为。"
        let card = try sample("普通记录", event: "2044-01-02", extra: text)
        let result = try points([card])
        XCTAssertEqual(result.map(\.day), ["2044-03-08", "2044-03-06"])
        XCTAssertEqual(result.map(\.kind), ["发生", "发生"])
        XCTAssertEqual(Set(result.map(\.id)).count, 2)
        for point in result {
            XCTAssertFalse(point.isRecordDate)
            XCTAssertEqual(point.refs, [LibraryReference(cardID: card.id, part: 1)])
            XCTAssertTrue(text.contains(point.text))
        }
    }

    func testIndependentDatesAndOutcomes() throws {
        let p = try points([sample("4月2日催吐了。4月3日有催吐的冲动，但忍住了。4月4日约好下次先说。")])
        XCTAssertEqual(p.filter { $0.kind == "发生" }.map(\.day), ["2044-04-02"])
        XCTAssertEqual(p.filter { $0.kind == "进展" }.map(\.day), ["2044-04-03"])
    }

    func testNoActionFromFeelingsQuestionsOrSuggestions() throws {
        for input in ["担心自己会催吐了。", "有催吐的念头。", "差点就催吐了。", "她没有催吐。", "催吐了吗？",
                      "如果催吐了会怎样？", "记不清是否催吐了。", "下次如果想催吐就先告诉我。",
                      "回顾往事，过去确实催吐了。", "回忆起4月2日催吐了。", "不想再催吐了。"] {
            XCTAssertFalse(try points([sample(input)]).contains { $0.kind == "发生" }, input)
        }
        XCTAssertEqual(try points([sample("有催吐的冲动。")]).first?.kind, "感受")
        XCTAssertEqual(try points([sample("讨论以前催吐的习惯。")]).first?.kind, "回顾")
        XCTAssertEqual(try points([sample("约好下次想催吐时先说出来。")]).first?.kind, "计划")
    }

    func testPhysicalVomitingAndNegatedReports() throws {
        for input in ["晕船，觉得恶心，后来吐了。", "胃不舒服吐了，不是催吐。", "今天没说有没有抠吐。"] {
            XCTAssertTrue(try points([sample(input)]).isEmpty)
        }
        XCTAssertEqual(try points([sample("她说一度犹豫，后来还是催吐了。")]).first?.kind, "发生")
        XCTAssertEqual(try points([sample("她说没忍住催吐了。")]).first?.kind, "发生")
    }

    func testSourceDateVersusSupplementDate() throws {
        let result = try points([sample("提到催吐。", event: "2044-03-10", extra: "约好有催吐冲动时先说出来。")])
        XCTAssertEqual(result.map(\.day), ["2044-05-12", "2044-03-10"])
        XCTAssertEqual(result.map(\.isRecordDate), [true, false])
        XCTAssertEqual(result.map { $0.refs.first?.part }, [1, 0])
    }

    func testDedupRetainsSourcesAndExcludesDrafts() throws {
        let a = try sample("4月7日催吐了。", id: "a")
        let b = try sample("4月7日催吐了。", id: "b")
        let group = try points([a, b, a])
        XCTAssertEqual(group.count, 1)
        XCTAssertEqual(group.first?.refs.map(\.cardID), ["a", "b"])
        XCTAssertTrue(try points([sample("催吐了。", layer: .hold), sample("催吐了。", draft: true),
                                  sample("催吐了。", state: "withered")]).isEmpty)
    }

    func testCrossYearAndInvalidDates() throws {
        let p = try points([sample("11月9日催吐了。", day: "2044-01-03")])
        XCTAssertEqual(p.first?.day, "2043-11-09")
        let bad = try points([sample("4月31日提到催吐。")])
        XCTAssertTrue(bad.allSatisfy { $0.isRecordDate && $0.day == "2044-04-21" })
    }

    func testSixTopicsAndNoAssumptionOfCompletion() throws {
        let cards = try [
            sample("想去复诊。", id: "a"), sample("计划去健身。", id: "b"),
            sample("明天上早班。", id: "c"), sample("下周打算去看房。", id: "d"),
            sample("提到相识纪念日。", id: "e"), sample("有催吐的冲动。", id: "f")
        ]
        let traces = LibraryTraces.build(cards)
        XCTAssertEqual(Set(traces.map(\.id)), ["eating", "visits", "fitness", "shifts", "home", "dates"])
        XCTAssertTrue(traces.allSatisfy { !$0.points.isEmpty })
        XCTAssertFalse(traces.flatMap(\.points).contains { $0.kind == "发生" })
    }
}
