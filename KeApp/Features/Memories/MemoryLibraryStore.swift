import Combine
import CryptoKit
import Foundation

/// A presentation overlay, deliberately separate from server-side edits and recall.
struct LibraryBin {
    let scope: String
    let base: URL

    init(scope: String, base: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]) {
        self.scope = scope
        self.base = base.appendingPathComponent("LibraryVisibility", isDirectory: true)
    }

    private func digest(_ value: String) -> String {
        Data(SHA256.hash(data: Data(value.utf8))).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
    }

    func key(_ id: String) -> String { digest(scope + "\u{0}" + id) }
    private var file: URL { base.appendingPathComponent(digest(scope) + ".json") }

    func read() throws -> [String] {
        do {
            let keys = try JSONDecoder().decode([String].self, from: Data(contentsOf: file))
            guard keys.allSatisfy({ $0.count == 44 }) else { throw CocoaError(.fileReadCorruptFile) }
            return keys
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
    }

    func write(_ keys: [String]) throws {
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        var directory = base
        var policy = URLResourceValues()
        policy.isExcludedFromBackup = true
        try directory.setResourceValues(policy)
        try JSONEncoder().encode(keys).write(to: file, options: [.atomic, .completeFileProtection])
    }

    static func isPrivate(_ flower: MemoryFlower) -> Bool {
        NebulaGroup.groupName(for: flower) == "亲密时刻" || flower.category == "亲密时刻"
    }

    static let didChange = Notification.Name("LibraryVisibilityDidChange")
}

struct LibrarySnapshot: Sendable {
    let cards: [LibraryCard]
    let traces: [LibraryTrace]

    static func build(_ input: [MemoryFlower]) -> Self {
        var seen = Set<String>()
        let eligible = input.filter {
            $0.isDrawable && !$0.isFromMenu && !$0.id.isEmpty && seen.insert($0.id).inserted
        }
        let rows = LibraryIndex.build(eligible)
        return Self(cards: rows, traces: LibraryTraces.build(rows))
    }
}

struct LibraryDisplay {
    var active = [LibraryCard]()
    var byID = [String: LibraryCard]()
    var trash = [LibraryCard]()
    var traces = [LibraryTrace]()
    var locked = 0

    init() {}

    init(_ snapshot: LibrarySnapshot, bin: LibraryBin, hidden: [String], unlocked: Bool) {
        var removed = [String: LibraryCard]()
        let exclusions = Set(hidden)
        for card in snapshot.cards {
            if !unlocked && LibraryBin.isPrivate(card.flower) {
                locked += 1
                continue
            }
            let key = bin.key(card.id)
            if exclusions.contains(key) {
                removed[key] = card
            } else {
                active.append(card)
                byID[card.id] = card
            }
        }
        trash = hidden.compactMap { removed[$0] }
        let available = byID
        traces = snapshot.traces.compactMap { trace in
            let points = trace.points.filter { point in
                !point.refs.isEmpty && point.refs.allSatisfy { ref in
                    available[ref.cardID]?.pieces.contains { $0.id == ref.part } == true
                }
            }
            guard !points.isEmpty else { return nil }
            return LibraryTrace(id: trace.id, title: trace.title, subject: trace.subject, icon: trace.icon, points: points)
        }
    }

    func related(_ id: String) -> [LibraryTrace] {
        traces.filter { t in t.points.contains { p in p.refs.contains { $0.cardID == id } } }
    }

    func impact(_ id: String) -> Int {
        traces.reduce(0) { count, trace in
            count + trace.points.filter { p in p.refs.contains { $0.cardID == id } }.count
        }
    }
}

@MainActor
final class MemoryLibraryStore: ObservableObject {
    @Published private(set) var display = LibraryDisplay()
    @Published private(set) var loading = false
    @Published private(set) var unlocked = false
    @Published private(set) var loaded = false
    @Published private(set) var problem: String?
    @Published var undoID: String?
    @Published var actionError: String?

    private let get: () async throws -> MemoryGardenPage
    private let bin: LibraryBin
    private var hidden = [String]()
    private var snapshot = LibrarySnapshot(cards: [], traces: [])

    init(bin: LibraryBin, get: @escaping () async throws -> MemoryGardenPage) {
        self.bin = bin
        self.get = get
    }

    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let input = try await get().flowers
            try Task.checkCancellation()
            let next = await Task.detached(priority: .userInitiated) { LibrarySnapshot.build(input) }.value
            try Task.checkCancellation()
            let saved = try bin.read()
            hidden = saved
            snapshot = next
            publish()
            problem = nil
            loaded = true
        } catch {
            guard !Task.isCancelled else { return }
            problem = loaded ? "暂时没有刷新成功，仍显示上次的记录。" : "暂时无法打开记忆库，请重试。"
        }
    }

    func allowPrivate(_ allow: Bool) {
        guard allow != unlocked else { return }
        unlocked = allow
        if !allow { undoID = nil }
        publish()
    }

    private func publish() {
        display = LibraryDisplay(snapshot, bin: bin, hidden: hidden, unlocked: unlocked)
    }

    @discardableResult
    func move(_ id: String, toBin: Bool) -> Bool {
        guard toBin ? display.byID[id] != nil : display.trash.contains(where: { $0.id == id }) else { return false }
        do {
            let key = bin.key(id)
            var keys = try bin.read()
            keys.removeAll { $0 == key }
            if toBin { keys.insert(key, at: 0) }
            try bin.write(keys)
            hidden = keys
            publish()
            undoID = toBin ? id : nil
            NotificationCenter.default.post(name: LibraryBin.didChange, object: bin.scope)
            return true
        } catch {
            actionError = "本机没有保存成功，记忆仍在原处。"
            return false
        }
    }
}
