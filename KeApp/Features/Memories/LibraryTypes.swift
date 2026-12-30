import Foundation

enum LibraryLayer: String, CaseIterable, Hashable, Sendable {
    case fixed = "核心", state = "状态", event = "事件", hold = "暂不分层"
}

enum LibrarySubject: String, CaseIterable, Hashable, Sendable {
    case health = "身体和健康", daily = "日常生活", together = "我们之间"
    case story = "我的故事", taste = "喜好和习惯", unfiled = "待分类"
}

enum LibraryFile: String, CaseIterable, Hashable, Sendable {
    case medicine = "我的药单", health = "身体近况", promises = "我们约好的事"
    case likes = "我的喜好", shifts = "班表作息", dates = "重要日子"
}

struct LibraryPiece: Identifiable, Sendable {
    let id: Int
    let day: String
    let text: String
}

struct LibraryCard: Identifiable, Sendable {
    var id: String { flower.id }
    let flower: MemoryFlower
    let layer: LibraryLayer
    let subject: LibrarySubject
    let pieces: [LibraryPiece]
    let latest: String
    let eventDay: String
    let files: [LibraryFile]
    let preference: String?
}

struct LibraryReference: Hashable, Identifiable, Sendable {
    var id: Self { self }
    let cardID: String
    let part: Int
}

struct LibraryPoint: Identifiable, Sendable {
    let id: String
    let day: String
    let isRecordDate: Bool
    let kind: String
    let title: String
    let text: String
    let refs: [LibraryReference]
}

struct LibraryTrace: Identifiable, Sendable {
    let id: String
    let title: String
    let subject: LibrarySubject
    let icon: String
    let points: [LibraryPoint]
}
