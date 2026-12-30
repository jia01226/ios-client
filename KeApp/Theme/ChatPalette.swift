import SwiftUI

/// 「柯」的默认日间主题和「我们」共用一张纸；不改「柯的」和用户自选主题。
enum IvoryPalette {
    static let paper: UInt32 = 0xFFFDFC
    static let ink: UInt32 = 0x3B3047
    static let caption: UInt32 = 0x765364
    static let gold: UInt32 = 0xC79855
    static let bronze: UInt32 = 0x976C38
    static let pink: UInt32 = 0xF3DDE4

    static func chatPaper(_ choice: CamelliaPalette) -> Color {
        choice == .blush ? Color(hex: paper) : choice.paper
    }
}

struct ChatPalette: Identifiable {
    let id: String
    let name: String
    let base: UInt32
    let ink: UInt32
    let accent: UInt32
    let tint: UInt32
    let send: UInt32
    /// 126：粉白那款的次要字色、发送键上的字色（白）、底下几团光晕有多浓
    var secondary: UInt32? = nil
    var onAccent: UInt32? = nil
    var glow: Double = 1
    var usesPlainPaper: Bool { id == Self.blushID }
    var reply: UInt32 {
        switch id {
        case "blush": return 0xFFFFFF
        case "moonlight-pink": return Morandi.reply
        case "champagne": return 0xF1E9DE
        case "oat": return 0xEDE7DE
        // 佳佳是轻雾粉（tint=0xE6C6D0）；柯用更浅的灰粉（她嫌原来太深）。
        case "pink": return 0xF5E4E7
        default: return 0xF0E4E2
        }
    }
    static let blushID = "blush"
    static let all: [ChatPalette] = [
        .init(id: blushID, name: "粉白", base: IvoryPalette.paper, ink: IvoryPalette.ink,
              accent: IvoryPalette.bronze, tint: IvoryPalette.pink, send: IvoryPalette.gold,
              secondary: IvoryPalette.caption, onAccent: 0xFFFFFF, glow: 0),
        .init(id: "moonlight-pink", name: "月光浅粉", base: Morandi.background, ink: Morandi.ink, accent: Morandi.rose, tint: Morandi.own, send: Morandi.send),
        .init(id: "champagne", name: "奶油香槟", base: 0xFFFCF7, ink: 0x40382E, accent: 0xA58E63, tint: 0xE8D6B5, send: 0xE1CFA8),
        .init(id: "rose", name: "焦糖玫瑰", base: 0xFCF7F3, ink: 0x493A35, accent: 0xA0796E, tint: 0xDDBEB0, send: 0xD9B4A5),
        .init(id: "oat", name: "燕麦奶咖", base: 0xFAF8F3, ink: 0x423B33, accent: 0x93816A, tint: 0xD7CAB6, send: 0xD3C2A8),
        .init(id: "pink", name: "雾粉白茶", base: 0xFDF8F9, ink: 0x493B41, accent: 0xA47D8A, tint: 0xE6C6D0, send: 0xDEBCC8),
    ]
}

extension Color {
    init(paletteHex value: UInt32) {
        self.init(red: Double((value >> 16) & 255) / 255,
                  green: Double((value >> 8) & 255) / 255,
                  blue: Double(value & 255) / 255)
    }
}


extension Palette {
    static func chat(_ choice: ChatPalette) -> Palette {
        let ink = Color(hex: choice.ink)
        let tint = Color(hex: choice.tint)
        let glass = choice.id == "moonlight-pink" ? Color(hex: Morandi.glass) : Color.white
        let card = choice.id == "moonlight-pink" ? Color(hex: Morandi.surface) : Color.white
        return Palette(
            bg: Color(hex: choice.base), card: card, cardElevated: card,
            separator: ink.opacity(0.08), textPrimary: ink,
            textSecondary: choice.secondary.map { Color(hex: $0) }
                ?? (choice.id == "moonlight-pink" ? Color(hex: Morandi.muted) : ink.opacity(0.66)),
            textOnAccent: choice.onAccent.map { Color(hex: $0) } ?? ink,
            accent: Color(hex: choice.accent), accentSoft: tint,
            bubbleKe: Color(hex: choice.reply), bubbleKeText: ink, bubbleMe: tint, bubbleMeText: ink,
            glassTint: glass, glassTintStrong: glass.opacity(0.12),
            glassEdge: glass.opacity(0.65), glassInnerLight: glass.opacity(0.3),
            glassShadow: ink.opacity(0.06), bedroomBg: Palette.night.bedroomBg,
            bedroomAccent: Palette.night.bedroomAccent,
            playPetal: Palette.day.playPetal
        )
    }
}
