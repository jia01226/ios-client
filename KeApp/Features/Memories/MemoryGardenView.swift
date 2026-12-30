import SwiftUI

enum LibraryRoute: Hashable {
    case results(LibraryLayer?, LibrarySubject?, LibraryFile?)
    case grid
    case trace(String)
    case card(LibraryReference, archived: Bool)
    case quotes, film
}

extension Theme {
    var libraryInk: Color { skin == .night ? pageAccent : KeColor.accentText }
    var libraryMuted: Color { skin == .night ? pageColor.textSecondary : KeColor.inkSoft }
}

struct MemoryTabView: View {
    @EnvironmentObject private var theme: Theme
    @Environment(\.floatingDockInset) private var dock
    @Environment(\.scenePhase) private var phase
    @StateObject private var library: MemoryLibraryStore
    let line: ChatLine
    var onOpenQuote: (AppQuote) -> Void
    var onClose: (() -> Void)?
    @State private var path: [LibraryRoute] = []
    @State private var page = 0
    @State private var impressionOpen = false
    @State private var opening = false

    init(line: ChatLine, onOpenQuote: @escaping (AppQuote) -> Void, onClose: (() -> Void)? = nil) {
        self.line = line; self.onOpenQuote = onOpenQuote; self.onClose = onClose
        let api = APIClient(baseURL: line.apiBaseURL)
        _library = StateObject(wrappedValue: MemoryLibraryStore(bin: LibraryBin(scope: line.rawValue)) {
            try await api.memoryGarden()
        })
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header
                Picker("记忆库", selection: $page) {
                    Text("记忆目录").tag(0)
                    Text("事件线索").tag(1)
                    Text("回收站").tag(2)
                }
                .pickerStyle(.segmented).padding(.horizontal, theme.metric.gapL)
                .padding(.bottom, 8).accessibilityIdentifier("memory-pages")
                if let issue = library.problem {
                    Button { refresh() } label: {
                        Label(issue, systemImage: "arrow.clockwise").font(.callout)
                    }.padding()
                }
                if !library.loaded {
                    Spacer()
                    if library.loading { ProgressView("正在整理目录…") }
                    Spacer()
                } else if page == 0 {
                    LibraryCatalog()
                } else if page == 1 {
                    LibraryTraceList(traces: library.display.traces) { path.append(.trace($0)) }
                } else {
                    LibraryResults(archived: true)
                }
            }
            .background(theme.pageBackground)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: LibraryRoute.self) { route in
                destination(route)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.pageBackground)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.visible, for: .navigationBar)
            }
        }
        .environmentObject(library)
        .tint(theme.pageAccent)
        .foregroundStyle(theme.pageColor.textPrimary)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if let id = library.undoID {
                    HStack {
                        Text("已移入本机回收站").font(.callout)
                        Spacer()
                        Button("撤销") { library.move(id, toBin: false) }
                            .foregroundStyle(theme.libraryInk).frame(minHeight: 44)
                    }
                    .padding(.horizontal, 20).background(.regularMaterial)
                    .task(id: id) {
                        try? await Task.sleep(for: .seconds(6))
                        if !Task.isCancelled && library.undoID == id { library.undoID = nil }
                    }
                }
                if onClose == nil { Color.clear.frame(height: dock) }
            }
        }
        .privacySensitive()
        .task { await library.refresh() }
        .onChange(of: phase) { _, next in
            if next == .background { closePrivate() }
        }
        .onDisappear { closePrivate() }
        .sheet(isPresented: $impressionOpen) {
            MemoryImpressionView(api: APIClient(baseURL: line.apiBaseURL))
        }
        .alert("展开亲密时刻？", isPresented: $opening) {
            Button("取消", role: .cancel) {}
            Button("展开") { library.allowPrivate(true) }
        } message: {
            Text("只在这次浏览时显示。离开记忆库或切到后台会重新收起。")
        }
        .alert("操作未完成", isPresented: Binding(get: { library.actionError != nil }, set: {
            if !$0 { library.actionError = nil }
        })) {
            Button("知道了") { library.actionError = nil }
        } message: { Text(library.actionError ?? "") }
    }

    private func closePrivate() {
        opening = false
        if library.unlocked {
            path.removeAll()
            library.allowPrivate(false)
        }
    }

    private func refresh() { Task { await library.refresh() } }

    private var header: some View {
        HStack(spacing: 0) {
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }.accessibilityLabel("返回").accessibilityIdentifier("memory-close")
            }
            Text("记忆库").font(KeFont.title(24).bold())
                .padding(.leading, onClose == nil ? 12 : 0).accessibilityAddTraits(.isHeader)
            Spacer()
            if library.unlocked || library.display.locked > 0 {
                Button {
                    if library.unlocked { closePrivate() } else { opening = true }
                } label: {
                    Image(systemName: library.unlocked ? "lock.open" : "lock")
                        .frame(width: 44, height: 44)
                }.accessibilityLabel(library.unlocked ? "收起亲密时刻" : "展开亲密时刻")
            }
            Button { refresh() } label: {
                Group {
                    if library.loading { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                }.frame(width: 44, height: 44)
            }.disabled(library.loading).accessibilityLabel("刷新记忆库")
            Menu {
                if line == .test1 {
                    Button("柯眼里的你", systemImage: "person.text.rectangle") { impressionOpen = true }
                        .accessibilityIdentifier("memory-impression")
                }
                Button("语录", systemImage: "quote.bubble") { path.append(.quotes) }
                Button("胶片", systemImage: "film") { path.append(.film) }
            } label: {
                Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
            }.accessibilityLabel("更多记忆")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8).padding(.vertical, 8)
    }

    @ViewBuilder private func destination(_ route: LibraryRoute) -> some View {
        switch route {
        case let .results(layer, subject, file):
            LibraryResults(layer: layer, subject: subject, file: file)
                .navigationTitle(file?.rawValue ?? subject?.rawValue ?? layer?.rawValue ?? "全部记忆")
        case .grid:
            LibraryTable().navigationTitle("目录总表")
        case let .trace(id):
            if let trace = library.display.traces.first(where: { $0.id == id }) {
                LibraryTimeline(trace: trace, cards: library.display.byID) {
                    path.append(.card($0, archived: false))
                }.navigationTitle(trace.title)
            } else {
                ContentUnavailableView("暂无可见节点", systemImage: "point.3.connected.trianglepath.dotted",
                                       description: Text("恢复来源记忆后，相关节点会重新出现。"))
            }
        case let .card(ref, archived):
            LibraryDetail(ref: ref, archived: archived) {
                if !path.isEmpty { path.removeLast() }
            }.navigationTitle(archived ? "已移出" : "记忆原文")
        case .quotes: AppQuotesView(line: line, onOpen: onOpenQuote).navigationTitle("语录")
        case .film: FilmQuotesView(line: line).navigationTitle("胶片")
        }
    }
}
