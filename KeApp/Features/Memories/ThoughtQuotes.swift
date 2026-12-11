import PhotosUI
import SwiftUI
import UIKit

// 11-30 她看了果果家的「单句收藏思考链」：「我也想要柯这样，懂我意思嘛」。
// 点开柯的小心思，按住一句收进来，印成胶片卡：上面一张图（默认夜色，可以换成自己的照片）、
// 她当时说的那句小字、柯心里那句大字、角上一个日期戳。按天排。跟「语录」分开存（语录是给柯学口吻的样本）。

struct ThoughtQuote: Codable, Identifiable, Equatable, Sendable {
    let id: Int
    let message_id: Int
    let text: String
    let her_text: String
    let said_at: String
    var image: String
    let created_at: String

    var day: String { String(said_at.prefix(10)) }
    var time: String { said_at.count >= 16 ? String(said_at.dropFirst(11).prefix(5)) : "" }
    /// 胶片角上的日期戳：26 11 30
    var stamp: String {
        let p = day.split(separator: "-")
        return p.count == 3 ? "\(p[0].suffix(2)) \(p[1]) \(p[2])" : day
    }
}

struct ThoughtQuotePage: Codable, Sendable { let quotes: [ThoughtQuote] }

@MainActor final class ThoughtQuotesStore: ObservableObject {
    private static var stores: [URL: ThoughtQuotesStore] = [:]
    static func shared(line: ChatLine) -> ThoughtQuotesStore {
        if let store = stores[line.apiBaseURL] { return store }
        let store = ThoughtQuotesStore(api: APIClient(baseURL: line.apiBaseURL))
        stores[line.apiBaseURL] = store
        return store
    }

    @Published private(set) var quotes: [ThoughtQuote] = []
    @Published private(set) var loading = false
    @Published var error: String?
    let api: APIClient
    private var images: [String: UIImage] = [:]

    init(api: APIClient) { self.api = api }

    func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do { quotes = try await api.thoughtQuotes(); error = nil }
        catch { if quotes.isEmpty { self.error = "胶片没拉下来，过会儿再试" } }
    }

    func isSaved(messageID: Int?, text: String) -> Bool {
        quotes.contains { $0.message_id == messageID && $0.text == text }
    }

    @discardableResult func save(messageID: Int, text: String) async -> Bool {
        do {
            let q = try await api.saveThoughtQuote(messageID: messageID, text: text)
            quotes.removeAll { $0.id == q.id }
            quotes.insert(q, at: 0)
            error = nil
            return true
        } catch {
            self.error = "这句没收上，再试一次"
            return false
        }
    }

    func remove(_ quote: ThoughtQuote) async {
        do { try await api.removeThoughtQuote(id: quote.id); quotes.removeAll { $0.id == quote.id } }
        catch { self.error = "没拿掉，再试一次" }
    }

    func setPhoto(_ quote: ThoughtQuote, data: Data) async {
        guard let image = UIImage(data: data),
              let jpeg = image.jpegData(compressionQuality: 0.82) else { return }
        do {
            let uploaded = try await api.uploadAttachment(data: jpeg, fileName: "胶片-\(quote.id).jpg", mimeType: "image/jpeg")
            let saved = try await api.setThoughtQuoteImage(id: quote.id, image: uploaded.url)
            images[saved.image] = image
            if let i = quotes.firstIndex(where: { $0.id == quote.id }) { quotes[i] = saved }
        } catch {
            self.error = "照片没换上，再试一次"
        }
    }

    func photo(_ path: String) async -> UIImage? {
        guard !path.isEmpty else { return nil }
        if let hit = images[path] { return hit }
        guard let data = try? await api.fetchMomentImageData(at: path), let image = UIImage(data: data) else { return nil }
        images[path] = image
        return image
    }
}

/// 小心思拆成一句一句（按句号、问号、叹号、换行），收的时候按住哪句收哪句
enum ThoughtSentences {
    static func split(_ text: String) -> [String] {
        var out: [String] = [], cur = ""
        for ch in text {
            cur.append(ch)
            if "。！？!?\n".contains(ch) {
                let s = cur.trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty { out.append(s) }
                cur = ""
            }
        }
        let tail = cur.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { out.append(tail) }
        return out
    }
}

// MARK: - 胶片页

struct FilmQuotesView: View {
    @ObservedObject private var store: ThoughtQuotesStore
    @State private var opened: ThoughtQuote?
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    init(line: ChatLine) { store = .shared(line: line) }

    private var days: [(String, [ThoughtQuote])] {
        Dictionary(grouping: store.quotes, by: \.day)
            .map { ($0.key, $0.value.sorted { $0.said_at > $1.said_at }) }
            .sorted { $0.0 > $1.0 }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                if store.quotes.isEmpty && !store.loading {
                    Text("点开柯的小心思，按住喜欢的那一句，就会印成一张胶片放在这里。")
                        .font(KeFont.body(14)).foregroundStyle(.white.opacity(0.55))
                        .padding(.top, 40)
                }
                ForEach(days, id: \.0) { day, items in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(Self.dayTitle(day)).font(KeFont.body(16, .semibold)).foregroundStyle(.white.opacity(0.9))
                            Spacer()
                            Text("\(items.count) 句").font(KeFont.body(12)).foregroundStyle(.white.opacity(0.55))
                        }
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(items) { q in
                                Button { opened = q } label: { FilmCard(quote: q, store: store, compact: true) }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("film-\(q.id)")
                            }
                        }
                    }
                }
                if let error = store.error {
                    Text(error).font(KeFont.body(12)).foregroundStyle(.white.opacity(0.55))
                }
            }
            .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 40)
        }
        .background(KeColor.night.ignoresSafeArea())
        .task { await store.load() }
        .refreshable { await store.load() }
        .sheet(item: $opened) { q in
            FilmDetailSheet(quote: store.quotes.first { $0.id == q.id } ?? q, store: store)
        }
    }

    static func dayTitle(_ day: String) -> String {
        let p = day.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? "\(p[1]) 月 \(p[2]) 日" : day
    }
}

/// 一张胶片：上面图（没换就是夜色和几点雪），角上日期戳；下面她那句小字、柯那句大字
struct FilmCard: View {
    let quote: ThoughtQuote
    @ObservedObject var store: ThoughtQuotesStore
    var compact = false
    @State private var image: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        NightSnow(seed: quote.id)
                    }
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(4 / 3, contentMode: .fit)
                .clipped()
                Text(quote.stamp)
                    .font(.system(size: compact ? 11 : 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(KeColor.note)
                    .padding(compact ? 6 : 10)
            }
            VStack(alignment: .leading, spacing: compact ? 4 : 8) {
                if !quote.her_text.isEmpty {
                    Text("她：" + quote.her_text)
                        .font(KeFont.body(compact ? 11 : 12))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(compact ? 1 : 3)
                }
                Text(quote.text)
                    .font(KeFont.title(compact ? 13 : 20))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(compact ? 3 : nil)
                    .fixedSize(horizontal: false, vertical: true)
                if !compact {
                    Text("\(FilmQuotesView.dayTitle(quote.day)) \(quote.time)")
                        .font(KeFont.body(12)).foregroundStyle(.white.opacity(0.55))
                }
            }
            .padding(compact ? 8 : 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(.black.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: compact ? 8 : 12, style: .continuous))
        .task(id: quote.image) { image = await store.photo(quote.image) }
        .accessibilityElement(children: .combine)
    }
}

/// 默认的图：夜色底上落几点雪，每张卡的雪不一样
struct NightSnow: View {
    let seed: Int
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(KeColor.night))
            var g = SeededRandom(seed: UInt64(max(1, seed)) &* 2654435761)
            for _ in 0..<40 {
                let x = g.next() * size.width, y = g.next() * size.height, r = 0.6 + g.next() * 1.8
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)),
                         with: .color(.white.opacity(0.25 + g.next() * 0.5)))
            }
            // 地上一层淡淡的雪
            let ground = Path(CGRect(x: 0, y: size.height * 0.82, width: size.width, height: size.height * 0.18))
            ctx.fill(ground, with: .color(.white.opacity(0.08)))
        }
    }
}

private struct SeededRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> CGFloat {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat((state >> 33) % 10_000) / 10_000
    }
}

struct FilmDetailSheet: View {
    let quote: ThoughtQuote
    @ObservedObject var store: ThoughtQuotesStore
    @State private var picked: PhotosPickerItem?
    @State private var busy = false
    @State private var confirmRemove = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                FilmCard(quote: quote, store: store)
                HStack(spacing: 12) {
                    PhotosPicker(selection: $picked, matching: .images) {
                        Label(busy ? "换照片中…" : "换照片", systemImage: "photo")
                            .font(KeFont.body(14, .medium))
                            .foregroundStyle(KeColor.night)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Capsule().fill(KeColor.accentSoft))
                    }
                    .disabled(busy)
                    Button { confirmRemove = true } label: {
                        Text("拿掉这张")
                            .font(KeFont.body(14))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .overlay(Capsule().stroke(.white.opacity(0.3), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .background(KeColor.night.ignoresSafeArea())
        .presentationDetents([.large])
        .onChange(of: picked) { _, item in
            guard let item else { return }
            busy = true
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { await store.setPhoto(quote, data: data) }
                busy = false
                picked = nil
            }
        }
        .alert("拿掉这张胶片？", isPresented: $confirmRemove) {
            Button("取消", role: .cancel) {}
            Button("拿掉", role: .destructive) { Task { await store.remove(quote); dismiss() } }
        } message: { Text("小心思原文还在聊天里，只是不在胶片里了。") }
    }
}
