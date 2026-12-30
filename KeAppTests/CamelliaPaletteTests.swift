import XCTest
import SwiftUI
import UIKit
@testable import KeApp

@MainActor
final class CamelliaPaletteTests: XCTestCase {
    // 126：多了「粉白」，排第一个，也是默认；11-17 又多四款白，暖的、粉的排前面
    func testPalettesWithBlushFirstAndNoOriginalBlue() {
        XCTAssertEqual(CamelliaPalette.allCases.map(\.rawValue),
                       ["blush", "pinkish", "lotus", "linen", "ivory", "cream", "fog", "mist", "white"])
        XCTAssertEqual(CamelliaPalette.allCases.map(\.label),
                       ["粉白", "淡粉白", "藕粉白", "米白", "暖白", "浅米色", "雾蓝白", "浅雾蓝", "冷白"])
    }

    func testMissingAndUnknownValuesFallBackToBlush() {
        for value in ["", "blue", "deleted-palette"] {
            XCTAssertEqual(CamelliaPalette.resolve(value), .blush)
        }
    }

    func testNeverChosenMeansBlushButExplicitChoiceIsKept() throws {
        let suite = "CamelliaPaletteTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(CamelliaPalette.stored(in: defaults), .blush)
        XCTAssertFalse(CamelliaPalette.hasExplicitChoice(in: defaults))
        defaults.set("ivory", forKey: CamelliaPalette.storageKey)
        XCTAssertEqual(CamelliaPalette.stored(in: defaults), .ivory)
        XCTAssertTrue(CamelliaPalette.hasExplicitChoice(in: defaults))
    }

    func testBlushPaperAndInksMatchTheApprovedMockup() {
        let (r, g, b) = CamelliaPalette.blush.paperRGB
        XCTAssertEqual(r * 255, 255, accuracy: 0.01)
        XCTAssertEqual(g * 255, 254, accuracy: 0.01)
        XCTAssertEqual(b * 255, 254, accuracy: 0.01)
        XCTAssertEqual(hex(CamelliaPalette.blush.inks.primary), 0x564653)
        XCTAssertEqual(hex(CamelliaPalette.blush.inks.secondary), 0x7A6572)
        XCTAssertEqual(hex(CamelliaPalette.blush.inks.accent), 0x8C617A)
        // 11-17 三页统一：挑哪张纸都是这套暖墨
        for palette in CamelliaPalette.allCases {
            XCTAssertEqual(hex(palette.inks.primary), 0x564653, palette.rawValue)
        }
    }

    // MARK: 126 聊天配色跟着换粉白（只在她没挑过纸色时）

    private func freshDefaults() throws -> (UserDefaults, String) {
        let suite = "BlushMigration.\(UUID().uuidString)"
        return (try XCTUnwrap(UserDefaults(suiteName: suite)), suite)
    }

    func testDefaultMoonlightPinkChatMovesToBlushOnce() throws {
        let (defaults, suite) = try freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("moonlight-pink", forKey: "app.chatPalette")   // 76 版替所有人写进去的默认
        Theme.migrateChatPaletteToBlush(defaults)
        XCTAssertEqual(defaults.string(forKey: "app.chatPalette"), ChatPalette.blushID)
        // 迁过一次以后她自己再换回月光浅粉，不会被再改
        defaults.set("moonlight-pink", forKey: "app.chatPalette")
        Theme.migrateChatPaletteToBlush(defaults)
        XCTAssertEqual(defaults.string(forKey: "app.chatPalette"), "moonlight-pink")
    }

    func testFreshInstallGetsBlushChat() throws {
        let (defaults, suite) = try freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        Theme.migrateChatPaletteToBlush(defaults)
        XCTAssertEqual(defaults.string(forKey: "app.chatPalette"), ChatPalette.blushID)
        XCTAssertEqual(ChatPalette.all.first?.id, ChatPalette.blushID)
    }

    func testExplicitChatOrPaperChoiceIsNotClobbered() throws {
        let (a, suiteA) = try freshDefaults()
        defer { a.removePersistentDomain(forName: suiteA) }
        a.set("champagne", forKey: "app.chatPalette")
        Theme.migrateChatPaletteToBlush(a)
        XCTAssertEqual(a.string(forKey: "app.chatPalette"), "champagne")

        let (b, suiteB) = try freshDefaults()
        defer { b.removePersistentDomain(forName: suiteB) }
        b.set("moonlight-pink", forKey: "app.chatPalette")
        b.set("ivory", forKey: CamelliaPalette.storageKey)   // 她自己挑过暖白
        Theme.migrateChatPaletteToBlush(b)
        XCTAssertEqual(b.string(forKey: "app.chatPalette"), "moonlight-pink")
        XCTAssertEqual(b.string(forKey: CamelliaPalette.storageKey), "ivory")
    }

    func testBlushChatPaletteUsesMockupInkAndWhiteSendGlyph() throws {
        let blush = try XCTUnwrap(ChatPalette.all.first { $0.id == ChatPalette.blushID })
        XCTAssertEqual(blush.name, "粉白")
        XCTAssertEqual(blush.base, 0xFFFDFC)
        XCTAssertEqual(blush.ink, 0x3B3047)
        XCTAssertEqual(blush.secondary, 0x765364)
        XCTAssertEqual(blush.accent, 0x976C38)
        XCTAssertTrue(blush.usesPlainPaper)
        XCTAssertEqual(blush.glow, 0)
        let palette = Palette.chat(blush)
        XCTAssertEqual(hex(palette.textOnAccent), 0xFFFFFF)
        XCTAssertEqual(hex(palette.textSecondary), 0x765364)
        XCTAssertEqual(hex(palette.bubbleMe), 0xF3DDE4)
        XCTAssertEqual(hex(palette.bubbleKe), 0xFFFFFF)
        XCTAssertEqual(hex(palette.bg), hex(RoseInk.paper))
        XCTAssertEqual(hex(palette.textPrimary), hex(RoseInk.title))
        XCTAssertEqual(blush.send, 0xC79855)
        XCTAssertEqual(blush.send, hex(RoseInk.pin))
        // 原来几款不受影响
        let moon = try XCTUnwrap(ChatPalette.all.first { $0.id == "moonlight-pink" })
        XCTAssertFalse(moon.usesPlainPaper)
        XCTAssertEqual(hex(Palette.chat(moon).textOnAccent), Morandi.ink)
    }

    func testChatAndCalendarShareDefaultPaperWithoutReplacingCustomPaper() {
        XCTAssertEqual(hex(IvoryPalette.chatPaper(.blush)), 0xFFFDFC)
        XCTAssertEqual(hex(IvoryPalette.chatPaper(.blush)), hex(RoseInk.paper))
        for paper in CamelliaPalette.allCases where paper != .blush {
            XCTAssertEqual(hex(IvoryPalette.chatPaper(paper)), hex(paper.paper))
        }
    }

    private func hex(_ color: Color) -> UInt32 {
        let c = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (UInt32((r * 255).rounded()) << 16) | (UInt32((g * 255).rounded()) << 8) | UInt32((b * 255).rounded())
    }

    func testPalettesRoundTripThroughLocalPreferences() throws {
        let suite = "CamelliaPaletteTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for palette in CamelliaPalette.allCases {
            defaults.set(palette.rawValue, forKey: CamelliaPalette.storageKey)
            XCTAssertEqual(CamelliaPalette.resolve(defaults.string(forKey: CamelliaPalette.storageKey) ?? ""), palette)
        }
    }

    func testColorComponentsAndMistStayInRange() {
        for palette in CamelliaPalette.allCases {
            let (r, g, b) = palette.paperRGB
            XCTAssertTrue([r, g, b].allSatisfy { (0.85...1).contains($0) })
            XCTAssertTrue((0...1).contains(palette.mistOpacity))
            XCTAssertTrue((0...1).contains(palette.mistSaturation))
        }
        XCTAssertEqual(CamelliaPalette.cream.paperRGB.0, 244.0 / 255.0, accuracy: 0.0001)
        XCTAssertEqual(CamelliaPalette.white.mistSaturation, 0)
    }
}

@MainActor final class CamelliaFastEntryTests: XCTestCase {
    func testRecentRowsKeepLockOrderAndExcludeDreams() async {
        func entry(_ id: Int, _ kind: String?, _ author: String) -> RemoteDiary {
            RemoteDiary(id: id, title: "", content: "", author: author, mood: nil,
                        created_at: "2026-01-01", locked_hidden: id == 2, comments: 0, kind: kind)
        }
        let rows = KeDiaryListView.filteredEntries([entry(1,nil,"柯"),entry(4,"dream","柯"),entry(2,nil,"ai"),entry(3,nil,"user")])
        XCTAssertEqual(rows.map(\.id),[2,1])
        XCTAssertTrue(KeDiaryListView.isLocked(rows[0]))
    }
    func testWarmTableReusesViewAndDiscardsWhenUnauthorized() async throws {
        let jar = HTTPCookieStorage.shared
        let url = TableSession.url
        let test = TableSession()
        let saved = (jar.cookies(for: url) ?? []).filter { $0.name == "ke_home" }
        saved.forEach { jar.deleteCookie($0) }
        defer { saved.forEach { jar.setCookie($0) } }
        let cookie = try XCTUnwrap(HTTPCookie(properties: [.domain:url.host!, .name:"ke_home", .value:"offline-unit-test", .path:url.path]))
        jar.setCookie(cookie)
        defer { jar.deleteCookie(cookie) }
        // No suspension before invalidating the web view: no live requests.
        test.prepare()
        let first = try XCTUnwrap(test.web)
        test.presented = true
        test.prepare()
        test.discardIfIdle()
        XCTAssertTrue(first === test.web)
        test.presented = false
        test.prepare()
        XCTAssertTrue(first === test.web)
        jar.deleteCookie(cookie)
        test.prepare()
        XCTAssertNil(test.web)
        XCTAssertFalse(test.authorized)
    }
}
