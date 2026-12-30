import SwiftUI

private extension LibraryCard {
    var sortDay: String { layer == .event && !eventDay.isEmpty ? eventDay : latest }

    var stamp: String {
        if layer == .event {
            if !eventDay.isEmpty { return "发生于 " + eventDay }
            return latest.isEmpty ? "发生日期不详" : "记录于 " + latest
        }
        return (layer == .state ? "最后更新 " : "记录于 ") + (latest.isEmpty ? "日期不详" : latest)
    }

    func matches(_ words: [Substring]) -> Bool {
        guard !words.isEmpty else { return true }
        let fields = [flower.title, flower.body, flower.changed ?? "", eventDay, latest,
                      layer.rawValue, subject.rawValue, preference ?? "", flower.category]
        let text = (fields + flower.quotes + pieces.map(\.day)).joined(separator: "\n")
        return words.allSatisfy { text.localizedStandardContains(String($0)) }
    }
}

struct LibraryResults: View {
    @EnvironmentObject private var library: MemoryLibraryStore
    @EnvironmentObject private var theme: Theme
    var layer: LibraryLayer?
    var subject: LibrarySubject?
    var file: LibraryFile?
    var archived = false
    @State private var query = ""
    @State private var duration = "全部"
    @State private var category: LibrarySubject?
    @State private var level: LibraryLayer?
    @FocusState private var editing: Bool

    private var rows: [LibraryCard] {
        let base = archived ? library.display.trash : library.display.active
        let tokens = query.split(whereSeparator: \.isWhitespace)
        let matches = base.filter { card in
            if let target = layer ?? level, card.layer != target { return false }
            if let target = subject ?? category, card.subject != target { return false }
            if let file, !card.files.contains(file) { return false }
            if file == .likes && duration != "全部" && duration != card.preference { return false }
            return card.matches(tokens)
        }
        return archived ? matches : matches.sorted {
            let a = file == nil ? $0.sortDay : $0.latest
            let b = file == nil ? $1.sortDay : $1.latest
            return a > b
        }
    }

    var body: some View {
        let items = rows
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if archived {
                    Text("只从这台手机的目录和线索中移出。原记忆和聊天不变，柯仍可能想起。")
                        .font(.subheadline).foregroundStyle(theme.libraryMuted).padding(.bottom, 12)
                } else if file == .medicine {
                    Text("这里只回看用药和调整记录。现在吃什么，请看「柯的 → 药盒」。")
                        .font(.subheadline).foregroundStyle(theme.libraryMuted).padding(.bottom, 12)
                    if library.display.traces.contains(where: { $0.id == "visits" }) {
                        NavigationLink(value: LibraryRoute.trace("visits")) {
                            Label("按时间看复诊与调药", systemImage: "calendar")
                                .foregroundStyle(theme.libraryInk).frame(minHeight: 44)
                        }
                    }
                }
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(theme.libraryMuted)
                    TextField("搜标题、原文或日期", text: $query)
                        .focused($editing).submitLabel(.search).accessibilityIdentifier("library-search")
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                        }.accessibilityLabel("清空搜索")
                    }
                }
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(theme.pageAccent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                if file == .likes {
                    Picker("喜好", selection: $duration) {
                        ForEach(["全部", "长期", "最近", "待确认"], id: \.self) { Text($0) }
                    }.pickerStyle(.segmented).padding(.top, 12)
                }
                HStack(spacing: 12) {
                    if layer == nil && !archived {
                        Menu {
                            Picker("分层", selection: $level) {
                                Text("全部层级").tag(nil as LibraryLayer?)
                                ForEach(LibraryLayer.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                            }
                        } label: { Text((level?.rawValue ?? "全部层级") + " ⌄").frame(minHeight: 44) }
                    } else if let layer {
                        Text(layer.rawValue)
                    }
                    if subject == nil && !archived && file == nil {
                        Menu {
                            Picker("主题", selection: $category) {
                                Text("全部主题").tag(nil as LibrarySubject?)
                                ForEach(LibrarySubject.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                            }
                        } label: { Text((category?.rawValue ?? "全部主题") + " ⌄").frame(minHeight: 44) }
                    }
                    Spacer()
                    Text("共 \(items.count) 条").foregroundStyle(theme.libraryMuted)
                }.frame(minHeight: 44).font(.subheadline).foregroundStyle(theme.libraryInk)
                if items.isEmpty {
                    let emptyBin = archived && query.isEmpty
                    ContentUnavailableView(emptyBin ? "回收站是空的" : "没有符合条件的记忆",
                                           systemImage: emptyBin ? "trash" : "magnifyingglass")
                }
                ForEach(items) { card in
                    Divider()
                    NavigationLink(value: LibraryRoute.card(.init(cardID: card.id, part: -1), archived: archived)) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(card.flower.title).font(KeFont.title(17).bold())
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(theme.libraryMuted)
                            }
                            Text(card.pieces.last?.text ?? card.flower.body)
                                .font(.callout).lineLimit(2).foregroundStyle(theme.libraryMuted)
                            Text([card.layer.rawValue, card.subject.rawValue, card.preference, card.stamp]
                                .compactMap { $0 }.joined(separator: " · "))
                                .font(.footnote).foregroundStyle(theme.libraryInk)
                        }
                        .multilineTextAlignment(.leading).padding(.vertical, 16).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("library-card")
                }
            }
            .padding(.horizontal, theme.metric.gapL).padding(.top, 12).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
    }
}

struct LibraryDetail: View {
    @EnvironmentObject private var library: MemoryLibraryStore
    @EnvironmentObject private var theme: Theme
    let ref: LibraryReference
    let archived: Bool
    let done: () -> Void
    @State private var confirming = false

    private var source: LibraryCard? {
        if archived { return library.display.trash.first { $0.id == ref.cardID } }
        return library.display.byID[ref.cardID]
    }

    var body: some View {
        if let card = source {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(card.flower.title).font(KeFont.title(22).bold())
                        Text([card.layer.rawValue, card.subject.rawValue, card.preference, card.stamp]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(theme.libraryInk)
                        if let change = card.flower.changed, !change.isEmpty {
                            Text("变化前后").font(ImpressionStyle.heading)
                            Text(change).lineSpacing(6)
                        }
                        ForEach(card.pieces) { piece in
                            VStack(alignment: .leading, spacing: 8) {
                                Divider()
                                HStack {
                                    Text(piece.id == 0 ? "最初记录" : "后来补记")
                                    Text(piece.day.isEmpty ? "日期不详" : piece.day)
                                    if piece.id == ref.part { Text("· 线索出处").bold() }
                                }.font(.subheadline).foregroundStyle(theme.libraryInk)
                                Text(piece.text).lineSpacing(6).textSelection(.enabled)
                            }.id(piece.id)
                        }
                        if !card.flower.quotes.isEmpty {
                            Text("原话").font(ImpressionStyle.heading)
                            ForEach(Array(card.flower.quotes.enumerated()), id: \.offset) { _, quote in
                                Text(quote).lineSpacing(6).textSelection(.enabled)
                            }
                        }
                        Text([card.flower.author == "ke" ? "柯写的" : "以前整理的",
                              card.flower.draft ? "草稿" : card.flower.certainty]
                            .filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.footnote).foregroundStyle(theme.libraryMuted)
                        if !archived {
                            ForEach(library.display.related(card.id)) { trace in
                                NavigationLink(value: LibraryRoute.trace(trace.id)) {
                                    Label("看完整线索 · " + trace.title, systemImage: trace.icon)
                                        .foregroundStyle(theme.libraryInk).frame(minHeight: 44)
                                }
                            }
                        }
                        Divider()
                        if archived {
                            Button {
                                if library.move(card.id, toBin: false) { done() }
                            } label: {
                                Label("恢复到记忆目录", systemImage: "arrow.uturn.backward")
                                    .frame(maxWidth: .infinity, minHeight: 48).foregroundStyle(theme.libraryInk)
                            }.accessibilityIdentifier("library-restore")
                        } else {
                            Button(role: .destructive) { confirming = true } label: {
                                Label("删除到回收站", systemImage: "trash")
                                    .frame(maxWidth: .infinity, minHeight: 48).foregroundStyle(Color.red)
                            }.accessibilityIdentifier("library-remove")
                            .alert("移入本机回收站？", isPresented: $confirming) {
                                Button("取消", role: .cancel) {}
                                Button("移入回收站", role: .destructive) {
                                    if library.move(card.id, toBin: true) { done() }
                                }
                            } message: {
                                Text(impact(card))
                            }
                        }
                    }.padding(theme.metric.gapL).frame(maxWidth: .infinity, alignment: .leading)
                }
                .onAppear { if ref.part > 0 { scroll.scrollTo(ref.part, anchor: .top) } }
            }
        } else {
            ContentUnavailableView("这条记忆已不在这里", systemImage: "tray")
        }
    }

    private func impact(_ card: LibraryCard) -> String {
        let n = library.display.impact(card.id)
        let scope = card.pieces.count > 1 ? "整条记忆和 \(card.pieces.count - 1) 段补记" : "这条记忆"
        let points = n == 0 ? "" : "，同时隐藏 \(n) 个关联节点"
        return "从本机目录移出\(scope)\(points)。可随时恢复。原记忆和聊天不变，柯仍可能想起。"
    }
}
