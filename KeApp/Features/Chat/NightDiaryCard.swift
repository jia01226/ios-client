import SwiftUI

// 128：刚才那一回结束，柯写了一篇「夜里」，服务器在聊天里发一条「夜里日记 · 刚才那一回」，
// 带一个附件 {url: "ke-night://<id>", name: "<tag 或第一行>", kind: "night"}。
// 聊天里只放两行摘要。点整张卡进日记评价，避免表单高度改变后盖住下一条消息。
private struct KeNightStoreKey: EnvironmentKey {
    static let defaultValue: NightStore? = nil
}

extension EnvironmentValues {
    /// 128：聊天时间线的格子里拿得到的「夜里」数据；没有（截图、预览）就只画卡、不出点评
    var keNightStore: NightStore? {
        get { self[KeNightStoreKey.self] }
        set { self[KeNightStoreKey.self] = newValue }
    }
}

struct NightDiaryCard: View {
    let message: Message
    let attachment: ChatAttachment
    var onOpen: () -> Void
    @Environment(\.keNightStore) private var store

    var body: some View {
        if let store, let id = attachment.nightID {
            NightDiaryCardLive(store: store, id: id, title: Self.title(message), fallback: attachment.name, onOpen: onOpen)
        } else {
            NightDiaryCardFace(title: Self.title(message), excerpt: Self.fallbackExcerpt(attachment.name), onOpen: onOpen)
                .frame(maxWidth: Theme.shared.metric.bubbleMaxWidth, alignment: .leading)
                .background(NightCardSurface())
        }
    }

    /// 卡上那一行字：服务器那条的第一行（「夜里日记 · 刚才那一回」），没有就用这个
    static let defaultTitle = "夜里日记 · 刚才那一回"
    static func title(_ message: Message) -> String {
        let first = message.text.split(whereSeparator: \.isNewline).first
            .map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        return first.isEmpty ? defaultTitle : first
    }

    /// 摘要：这一篇的正文开头（压成一行，卡上最多两行）；还没拉到就先用附件名（tag 或第一行）
    static func excerpt(_ entry: RemoteNight?, fallback: String) -> String {
        if let entry {
            let text = NightText.preview(entry.content)
            if text != "……" { return text }
        }
        return fallbackExcerpt(fallback)
    }

    static func fallbackExcerpt(_ name: String) -> String {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? "点开看柯写的那一篇" : value
    }
}

private struct NightDiaryCardLive: View {
    @ObservedObject var store: NightStore
    let id: Int
    let title: String
    let fallback: String
    var onOpen: () -> Void

    var body: some View {
        NightDiaryCardFace(
            title: title,
            excerpt: NightDiaryCard.excerpt(store.entry(id), fallback: fallback),
            onOpen: onOpen
        )
        .frame(maxWidth: Theme.shared.metric.bubbleMaxWidth, alignment: .leading)
        .background(NightCardSurface())
        .task(id: id) { await store.ensure(id) }
        .accessibilityIdentifier("night-card-\(id)")
    }
}

private struct NightDiaryCardFace: View {
    let title: String
    let excerpt: String
    var onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "moon.stars")
                        .font(.system(size: 13, weight: .light))
                        .foregroundStyle(Ink.meText)
                        .accessibilityHidden(true)
                    Text(title).font(Ink.song(13)).foregroundStyle(Ink.secondary).lineLimit(1)
                    Spacer(minLength: 4)
                    Text("查看与评价 ›").font(Ink.song(13)).foregroundStyle(Ink.accent)
                        .lineLimit(1).fixedSize()
                }
                // 两行的位置一直留着：那一篇拉回来以前和以后一样高，格子不变大小
                Text(excerpt)
                    .font(Ink.song(15.5))
                    .foregroundStyle(Ink.primary)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)：\(excerpt)")
        .accessibilityHint("查看全文，给这篇日记评价")
        .accessibilityAddTraits(.isButton)
    }
}

/// 128：卡的底：和气泡一样平的一块（不描边、不加影子），纸色固定浅色，上面的墨色字永远看得清
private struct NightCardSurface: View {
    var body: some View {
        RoundedRectangle(cornerRadius: CGFloat(Theme.shared.bubbleCornerRadius), style: .continuous)
            .fill(Theme.shared.nightCardPaper)
            .allowsHitTesting(false)
    }
}
