import XCTest
@testable import KeApp

@MainActor final class LibraryStoreTests: XCTestCase {
    private func temporaryFolder() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        return root
    }

    private func sample(_ id: String, state: String = "bloom", source: String? = nil,
                        group: String? = nil, category: String = "工作") throws -> MemoryFlower {
        var fields: [String: Any] = [
            "id": id, "state": state, "category": category, "author": "fixture",
            "title": "title-\(id)", "body": "body-\(id)", "quotes": ["quote-\(id)"]
        ]
        fields["source"] = source
        fields["group"] = group
        return try JSONDecoder().decode(MemoryFlower.self, from: JSONSerialization.data(withJSONObject: fields))
    }

    private func makeStore(_ bin: LibraryBin, _ rows: [MemoryFlower]) -> MemoryLibraryStore {
        MemoryLibraryStore(bin: bin) { MemoryGardenPage(categories: [], flowers: rows) }
    }

    func testLocalMovesSurviveRecreationWithoutSavingContentOrCrossingScopes() async throws {
        let base = try temporaryFolder()
        let first = LibraryBin(scope: UUID().uuidString, base: base)
        let other = LibraryBin(scope: UUID().uuidString, base: base)
        let a = try sample(UUID().uuidString)
        let b = try sample(UUID().uuidString)
        let rows = [a, b]
        let store = makeStore(first, rows)
        await store.refresh()
        XCTAssertTrue(store.loaded)
        XCTAssertTrue(store.move(a.id, toBin: true))
        XCTAssertFalse(store.move(a.id, toBin: true))
        XCTAssertTrue(store.move(b.id, toBin: true))
        XCTAssertEqual(store.undoID, b.id)
        XCTAssertEqual(store.display.trash.map(\.id), [b.id, a.id])
        XCTAssertEqual(try first.read(), [first.key(b.id), first.key(a.id)])
        XCTAssertNotEqual(first.key(a.id), other.key(a.id))
        let files = try FileManager.default.contentsOfDirectory(at: first.base, includingPropertiesForKeys: nil)
        let file = try XCTUnwrap(files.first { $0.pathExtension == "json" })
        let saved = file.lastPathComponent + (try String(contentsOf: file, encoding: .utf8))
        XCTAssertFalse(saved.contains(first.scope))
        for row in rows {
            for plain in [row.id, row.title, row.body] + row.quotes {
                XCTAssertFalse(saved.contains(plain))
            }
        }

        let secondLine = makeStore(other, rows)
        await secondLine.refresh()
        XCTAssertEqual(secondLine.display.active.map(\.flower), rows)
        XCTAssertTrue(secondLine.move(b.id, toBin: true))
        let reopened = makeStore(LibraryBin(scope: first.scope, base: base), rows)
        await reopened.refresh()
        XCTAssertTrue(reopened.display.active.isEmpty)
        XCTAssertEqual(reopened.display.trash.map(\.flower), [b, a])
        XCTAssertTrue(reopened.move(b.id, toBin: false))
        XCTAssertNil(reopened.undoID)
        XCTAssertEqual(reopened.display.byID[b.id]?.flower, b)
        XCTAssertEqual(try first.read(), [first.key(a.id)])
        XCTAssertEqual(try other.read(), [other.key(b.id)])
    }

    func testSourceEligibilityAndPrivateVisibilityAlsoApplyToTrash() async throws {
        let bin = LibraryBin(scope: UUID().uuidString, base: try temporaryFolder())
        let rows = try [
            sample(""), sample("gone", state: "withered"), sample("external", source: "menu"),
            sample("regular", source: "menu"), sample("regular"), sample("regular", state: "bud"),
            sample("archived", state: "fallen"), sample("drafting", state: "bud"),
            sample("group", group: "亲密时刻"), sample("category", category: "亲密时刻"),
            sample("fallback", category: "恋爱")
        ]
        let store = makeStore(bin, rows)
        await store.refresh()
        let plain = ["regular", "archived", "drafting"]
        XCTAssertEqual(store.display.active.map(\.id), plain)
        XCTAssertEqual(Set(store.display.byID.keys), Set(plain))
        XCTAssertEqual(store.display.byID["regular"]?.flower.state, "bloom")
        XCTAssertEqual(store.display.locked, 3)
        XCTAssertFalse(store.move("group", toBin: true))
        store.allowPrivate(true)
        XCTAssertEqual(store.display.locked, 0)
        XCTAssertEqual(store.display.active.count, plain.count + 3)
        XCTAssertTrue(store.move("group", toBin: true))
        store.allowPrivate(false)
        XCTAssertNil(store.undoID)
        XCTAssertTrue(store.display.trash.isEmpty)
        XCTAssertEqual(store.display.locked, 3)
        XCTAssertFalse(store.move("group", toBin: false))
        store.allowPrivate(true)
        XCTAssertEqual(store.display.trash.map(\.id), ["group"])
        XCTAssertTrue(store.move("group", toBin: false))
    }

    func testEveryPointRequiresEverySourceAndPartAndImpactCountsPoints() async throws {
        let bin = LibraryBin(scope: UUID().uuidString, base: try temporaryFolder())
        let cards = LibraryIndex.build(try [sample("a"), sample("b"), sample("secret", group: "亲密时刻")])
        let a = LibraryReference(cardID: "a", part: 0)
        let b = LibraryReference(cardID: "b", part: 0)
        let secret = LibraryReference(cardID: "secret", part: 0)
        func point(_ id: String, _ refs: [LibraryReference]) -> LibraryPoint {
            LibraryPoint(id: id, day: "", isRecordDate: true, kind: "提及", title: id, text: "fixture", refs: refs)
        }
        func trace(_ id: String, _ points: [LibraryPoint]) -> LibraryTrace {
            LibraryTrace(id: id, title: id, subject: .daily, icon: "clock", points: points)
        }
        let snapshot = LibrarySnapshot(cards: cards, traces: [
            trace("combined", [point("both", [a, b]), point("one", [a]), point("empty", []),
                               point("stale", [a, LibraryReference(cardID: "b", part: 1)]),
                               point("missing", [a, LibraryReference(cardID: "unknown", part: 0)])]),
            trace("protected", [point("mix", [secret, b])])
        ])
        let locked = LibraryDisplay(snapshot, bin: bin, hidden: [], unlocked: false)
        XCTAssertEqual(locked.traces.map(\.id), ["combined"])
        XCTAssertEqual(locked.traces.first?.points.map(\.id), ["both", "one"])
        XCTAssertEqual(locked.impact("a"), 2)
        XCTAssertEqual(locked.impact("b"), 1)
        XCTAssertTrue(locked.related("secret").isEmpty)
        let visible = LibraryDisplay(snapshot, bin: bin, hidden: [], unlocked: true)
        XCTAssertEqual(visible.related("b").map(\.id), ["combined", "protected"])
        XCTAssertEqual(visible.impact("b"), 2)
        let removed = LibraryDisplay(snapshot, bin: bin, hidden: [bin.key("b")], unlocked: true)
        XCTAssertEqual(removed.traces.map(\.id), ["combined"])
        XCTAssertEqual(removed.traces.first?.points.map(\.id), ["one"])
        XCTAssertEqual(removed.impact("a"), 1)
        XCTAssertEqual(removed.impact("b"), 0)
        XCTAssertNil(removed.byID["b"])
        XCTAssertTrue(removed.related("b").isEmpty)
    }

    func testCorruptBinCannotResurrectHiddenRowsOrBeOverwritten() async throws {
        let bin = LibraryBin(scope: UUID().uuidString, base: try temporaryFolder())
        let rows = try [sample("visible"), sample("hidden")]
        try bin.write([bin.key("hidden")])
        let store = makeStore(bin, rows)
        await store.refresh()
        let files = try FileManager.default.contentsOfDirectory(at: bin.base, includingPropertiesForKeys: nil)
        let file = try XCTUnwrap(files.first { $0.pathExtension == "json" })
        let corrupt = Data(#"["short"]"#.utf8)
        try corrupt.write(to: file, options: .atomic)
        XCTAssertThrowsError(try bin.read())
        await store.refresh()
        XCTAssertTrue(store.loaded)
        XCTAssertFalse(store.loading)
        XCTAssertNotNil(store.problem)
        XCTAssertEqual(store.display.active.map(\.id), ["visible"])
        XCTAssertEqual(store.display.trash.map(\.id), ["hidden"])
        XCTAssertFalse(store.move("visible", toBin: true))
        XCTAssertNotNil(store.actionError)
        XCTAssertEqual(try Data(contentsOf: file), corrupt)
        let reopened = makeStore(bin, rows)
        await reopened.refresh()
        XCTAssertFalse(reopened.loaded)
        XCTAssertTrue(reopened.display.active.isEmpty)
        XCTAssertNotNil(reopened.problem)
    }

    func testBlockedDirectoryDoesNotPublishAnUnpersistedMove() async throws {
        let bin = LibraryBin(scope: UUID().uuidString, base: try temporaryFolder())
        let row = try sample("example")
        let store = makeStore(bin, [row])
        await store.refresh()
        let obstruction = bin.base.deletingLastPathComponent().appendingPathComponent(bin.base.lastPathComponent)
        try Data("blocked".utf8).write(to: obstruction)
        XCTAssertThrowsError(try bin.write([bin.key(row.id)]))
        XCTAssertFalse(store.move(row.id, toBin: true))
        XCTAssertNotNil(store.actionError)
        XCTAssertNil(store.undoID)
        XCTAssertEqual(store.display.active.map(\.flower), [row])
        XCTAssertTrue(store.display.trash.isEmpty)
    }
}
