import SwiftUI
import UIKit

// 98：「柯的」六个入口：日记、梦、抽屉、塔罗、朋友圈、记忆。140 起是半朵山茶，见下面 KeSpaceView。
// 1116 她：抽屉挪进日记里（日记页里点进去），原来抽屉那一瓣放药盒（从「我们」页挪过来，那页只留日历）。

enum CamelliaEntry: String, CaseIterable, Identifiable {
    case diary, dream, drawer, tarot, moments, table, memory, meds, wheel
    var id: String { rawValue }
    var label: String {
        switch self {
        case .diary: "日记"
        case .dream: "梦"
        case .drawer: "抽屉"
        case .tarot: "塔罗"
        case .table: "牌桌"
        case .moments: "朋友圈"
        case .memory: "记忆"
        case .meds: "药盒"
        case .wheel: "转盘"
        }
    }
    var english: String {
        switch self {
        case .diary: "Dear diary"
        case .dream: "In dreams"
        case .drawer: "Kept close"
        case .tarot: "Written in stars"
        case .table: "At the table"
        case .moments: "Little moments"
        case .memory: "To remember"
        case .meds: "Take care"
        case .wheel: "Round and round"
        }
    }
    var tagline: String {
        switch self {
        case .diary: "把今天，慢慢写给你。"
        case .dream: "昨晚的梦里，也有你。"
        case .drawer: "悄悄收好的小小珍藏。"
        case .tarot: "抽一张，和你慢慢聊。"
        case .table: "抽四张牌，陪我玩一局。"
        case .moments: "一些想和你分享的小事。"
        case .memory: "你说过的话，我记着。"
        case .meds: "按时吃药，我看着呢。"
        case .wheel: "拿不定主意，就让它转一下。"
        }
    }
    var action: String {
        switch self {
        case .diary: "翻开日记"
        case .dream: "走进梦里"
        case .drawer: "打开抽屉"
        case .tarot: "进入塔罗"
        case .table: "开一局"
        case .moments: "看看动态"
        case .memory: "翻阅记忆"
        case .meds: "打开药盒"
        case .wheel: "转一转"
        }
    }
}

// MARK: - 柯留下的东西

struct CamelliaEvent: Equatable {
    let entry: CamelliaEntry
    let at: String          // 服务器时间字符串（yyyy-MM-dd HH:mm…），能直接比大小
    let title: String
    let excerpt: String
}

@MainActor final class KeCamelliaStore: ObservableObject {
    /// 137：每条线路一份（连同朋友圈那份、同一个 APIClient）。切回来先画上次那条，再在后台刷新。
    private static var all: [String: (camellia: KeCamelliaStore, moments: MomentsStore)] = [:]
    static func shared(_ line: ChatLine) -> (camellia: KeCamelliaStore, moments: MomentsStore) {
        if let stores = all[line.rawValue] { return stores }
        let api = APIClient(baseURL: line.apiBaseURL)
        let stores = (camellia: KeCamelliaStore(api: api, scope: line.rawValue), moments: MomentsStore(api: api, scope: line.rawValue))
        all[line.rawValue] = stores
        return stores
    }

    @Published private(set) var latest: [CamelliaEntry: CamelliaEvent] = [:]
    private(set) var diaryPreview: [RemoteDiary] = []
    @Published private(set) var loaded = false
    private let api: APIClient
    private let defaults = UserDefaults.standard
    private var loading: Task<Void, Never>?
    private var lastLoad: Date?
    private let libraryBin: LibraryBin
    init(api: APIClient, scope: String = ChatLine.test1.rawValue) {
        self.api = api
        libraryBin = LibraryBin(scope: scope)
    }
    func invalidateMemory() {
        latest[.memory] = nil
        lastLoad = nil
    }

    /// 137：拉一遍放在不跟着页面走的 Task 里：拉到一半切走了也拉完，不会被取消成「什么都没有」。
    /// onlyIfStale（回前台）：5 分钟内四样都拉到过，就不再拉。
    func load(onlyIfStale: Bool = false) async {
        if let loading { await loading.value; return }
        if onlyIfStale, let lastLoad, Date().timeIntervalSince(lastLoad) < 5 * 60 { return }
        let task = Task { await self.fetch() }
        loading = task
        await task.value
        loading = nil
    }

    private func fetch() async {
        // 137：四样一起问（以前一个等一个）
        async let diaries = try? api.fetchDiaries(query: "", offset: 0, limit: 30)
        async let momentRows = try? api.fetchMoments()
        async let drawerPage = try? api.fetchDrawer()
        async let garden = try? api.memoryGarden()
        let diaryRows = await diaries
        if let diaryRows { diaryPreview = KeDiaryListView.filteredEntries(diaryRows) }
        let (moments, drawer, page) = await (momentRows, drawerPage, garden)
        // 哪一样没接上，就留着上次的，不让那行字突然没了
        var found = latest
        let ke: Set<String> = ["柯", "ke", "ai", "assistant"]
        if let rows = diaryRows {
            found[.diary] = nil; found[.dream] = nil
            for row in rows where !row.locked_hidden && ke.contains(row.author ?? "柯") {
                let entry: CamelliaEntry = row.kind == "dream" ? .dream : .diary
                if found[entry].map({ $0.at < row.created_at }) ?? true {
                    found[entry] = CamelliaEvent(entry: entry, at: row.created_at, title: row.title, excerpt: Self.firstLine(row.content))
                }
            }
        }
        if let rows = moments {
            found[.moments] = nil
            for row in rows where row.author != "user" {
                if found[.moments].map({ $0.at < row.created_at }) ?? true {
                    found[.moments] = CamelliaEvent(entry: .moments, at: row.created_at, title: "柯的朋友圈", excerpt: Self.firstLine(row.content))
                }
            }
        }
        // 110：柯往抽屉里放了便签、小画，也算（不推送）
        if let drawer {
            found[.drawer] = nil
            for item in drawer.outside {
                let at = KeDrawerPage.when(item)
                if found[.drawer].map({ $0.at < at }) ?? true {
                    let excerpt = item.kind == "pixel" ? "画了一幅小画" : (item.visibility == "teaser" ? "锁上了一件东西" : Self.firstLine(item.content))
                    found[.drawer] = CamelliaEvent(entry: .drawer, at: at, title: item.title, excerpt: excerpt)
                }
            }
        }
        if let page {
            found[.memory] = nil
            let hidden = try? Set(libraryBin.read())
            for flower in page.flowers where flower.author == "ke" && flower.isDrawable {
                guard !flower.isFromMenu, !LibraryBin.isPrivate(flower),
                      hidden?.contains(libraryBin.key(flower.id)) == false else { continue }
                guard let at = flower.written_at else { continue }
                if found[.memory].map({ $0.at < at }) ?? true {
                    found[.memory] = CamelliaEvent(entry: .memory, at: at, title: flower.title, excerpt: Self.firstLine(flower.body))
                }
            }
        }
        latest = found
        loaded = true
        let complete = diaryRows != nil && moments != nil && drawer != nil && page != nil
        lastLoad = complete ? .now : nil
    }

    private func seenKey(_ e: CamelliaEntry) -> String { "camellia.seen." + e.rawValue }
    func isNew(_ e: CamelliaEvent) -> Bool { e.at > (defaults.string(forKey: seenKey(e.entry)) ?? "") }
    func markSeen(_ entry: CamelliaEntry) {
        guard let at = latest[entry]?.at else { return }
        defaults.set(at, forKey: seenKey(entry))
        objectWillChange.send()
    }
    /// 还没看过的里面最新的一条；都看过了，就是最新的一条。
    var current: CamelliaEvent? {
        let all = latest.values.sorted { ($0.at, $0.entry.rawValue) > ($1.at, $1.entry.rawValue) }
        return all.first(where: isNew) ?? all.first
    }
    static func firstLine(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
        return line.count > 40 ? String(line.prefix(40)) + "…" : line
    }
}

// MARK: - 页面

/// 140：「柯的」换成半朵山茶（Design/KeHalfBloomReview，她 10-31 定的）：右边半朵大花，左边六个入口。
/// 转花只是选（松手吸到最近一档，每档 60°）；点名字花转过去、转完直接进（她：「直接点，然后花转动」）。
/// 柯留下的新东西收成下面一行字（以前的卡片），名字旁边一个小点，都是真数据，看过就没了。
/// 换之前的花枝蝴蝶在 backup/ke-camellia-before-halfbloom-1031 分支。
struct KeSpaceView: View {
    @EnvironmentObject private var theme: Theme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool {
        #if DEBUG
        systemReduceMotion || ProcessInfo.processInfo.arguments.contains("-ui-test-reduce-motion")
        #else
        systemReduceMotion
        #endif
    }
    @Environment(\.scenePhase) private var scenePhase
    let line: ChatLine
    var onOpenQuote: (AppQuote) -> Void
    @ObservedObject private var store: KeCamelliaStore
    @ObservedObject private var moments: MomentsStore
    /// 1116：药盒的数据跟「我们」页共用一份（UsPondStores），这一瓣下面写「睡前的还没吃」
    @ObservedObject private var book: NotebookStore
    @State private var open: CamelliaEntry?
    /// 123：日记是从下面那行字点开的（写的是一篇日记，就落在「日记」那一栏）
    @State private var diaryFromCard = false
    /// 记的是入口的名字，不是下标
    @AppStorage("camellia.selected") private var savedSelection = CamelliaEntry.diary.rawValue
    @State private var step: Int
    @GestureState(resetTransaction: Transaction(animation: .easeOut(duration: 0.45))) private var drag: CGFloat = 0
    @State private var entering: Task<Void, Never>?
    /// 126：底栏浮在页面上，让出它那一截
    @Environment(\.floatingDockInset) private var dockInset

    // 11-17 她：「加一个转盘放在塔罗下面」——七个入口，花一圈分七格
    private static let order: [CamelliaEntry] = [.diary, .dream, .moments, .table, .memory, .meds, .tarot, .wheel]
    private static func wrap(_ n: Int) -> Int { ((n % order.count) + order.count) % order.count }
    private var selected: CamelliaEntry { Self.order[Self.wrap(step)] }

    init(line: ChatLine, onOpenQuote: @escaping (AppQuote) -> Void) {
        self.line = line; self.onOpenQuote = onOpenQuote
        // 137：每条线路一份，切页不重建
        let stores = KeCamelliaStore.shared(line)
        _store = ObservedObject(wrappedValue: stores.camellia)
        _moments = ObservedObject(wrappedValue: stores.moments)
        _book = ObservedObject(wrappedValue: UsPondStores.shared(line).book)
        let saved = CamelliaEntry(rawValue: UserDefaults.standard.string(forKey: "camellia.selected") ?? "") ?? .diary
        let index = Self.order.firstIndex(of: saved) ?? 0
        _step = State(initialValue: index)
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height - dockInset
            let s = min(w / 390, max(0.62, h / 720))
            let pitch = 68 * s
            let center = h * 0.39
            let flower = min(w * 0.96, h * 0.54)
            let location = CGFloat(step) - drag / pitch
            let nearest = Int(location.rounded())
            ZStack {
                CamelliaBloom(motion: .menu, phase: reduceMotion ? 0 : location)
                    .frame(width: flower, height: flower)
                    .contentShape(Circle())
                    .onTapGesture { entering?.cancel(); turn(to: step + 1) }
                    .position(x: w / 2, y: h - 28 * s)
                Text("A world in bloom.").font(KeFont.script(32 * s, .title))
                    .foregroundStyle(Cool.ink).accessibilityAddTraits(.isHeader)
                    .position(x: w / 2, y: h * 0.08)
                ForEach((nearest - 3)...(nearest + 3), id: \.self) { index in
                    let delta = CGFloat(index) - location
                    name(Self.order[Self.wrap(index)], s: s, distance: abs(delta))
                        .position(x: w / 2, y: center + pitch * delta)
                }
                below(s: s)
                    .frame(width: w - 48)
                    .multilineTextAlignment(.center)
                    .position(x: w / 2, y: h * 0.655)
            }
            .frame(width: w, height: geo.size.height)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 10)
                    .updating($drag) { value, offset, _ in
                        offset = reduceMotion ? 0 : value.translation.height
                    }
                    .onChanged { _ in entering?.cancel() }
                    .onEnded { value in
                        let dy = value.translation.height
                        guard abs(dy) > abs(value.translation.width) else { return }
                        let glide = max(-pitch, min(pitch, (value.predictedEndTranslation.height - dy) * 0.22))
                        turn(to: step - Int(((dy + glide) / pitch).rounded()))
                    }
            )
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .task { await refresh() }
        .task {
            // Let the flower draw first; preparing the table never starts a hand.
            await Task.yield()
            guard !Task.isCancelled, line == .test1 else { return }
            TableSession.shared.prepare()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            if open != .table { TableSession.shared.discardIfIdle() }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await refresh(onlyIfStale: true) } } }
        .sensoryFeedback(.selection, trigger: step)
        // 塔罗抽完交给柯、抽屉里「去找柯要」：都会回聊天，盖着的页面先收起来
        .onReceive(NotificationCenter.default.publisher(for: LibraryBin.didChange)) { event in
            if event.object as? String == line.rawValue { store.invalidateMemory() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tarotReadingRequest)) { _ in open = nil }
        .fullScreenCover(item: $open) { entry in
            destination(entry).environmentObject(theme)
                .swipeBackToClose { open = nil }
                // 朋友圈跟着手机系统（像微信），别的页面跟 App 的昼夜
                // 塔罗用深色桌布，记忆目录跟随 App 的昼夜
                .preferredColorScheme(entry == .moments ? (UIScreen.main.traitCollection.userInterfaceStyle == .dark ? .dark : .light)
                                      : entry == .tarot ? .dark : (theme.skin == .night ? .dark : .light))
        }
    }

    // MARK: 花

    private func turn(to target: Int) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.45)) { step = target }
        savedSelection = selected.rawValue
    }

    /// 点名字：花走最短的路转过去，转完直接进；已经选中的、或者减弱动态，马上进
    private func tapName(_ entry: CamelliaEntry) {
        entering?.cancel()
        guard let index = Self.order.firstIndex(of: entry) else { return }
        let n = Self.order.count
        let diff = ((index - Self.wrap(step) + n / 2) % n + n) % n - n / 2
        let moved = diff != 0
        turn(to: step + diff)
        guard moved, !reduceMotion, entry != .table, entry != .diary else { go(entry); return }
        entering = Task {
            try? await Task.sleep(for: .milliseconds(460))
            guard !Task.isCancelled else { return }
            go(entry)
        }
    }

    // 只有文字随距离退焦，花瓣始终清晰。
    private func name(_ entry: CamelliaEntry, s: CGFloat, distance: CGFloat) -> some View {
        let on = entry == selected
        let fresh = store.latest[entry].map(store.isNew) ?? false
        let focus = max(0, 1 - distance)
        return Button { tapName(entry) } label: {
            Text(entry.label).font(KeFont.title(36 * s)).tracking(2)
                .lineLimit(1).fixedSize()
                .foregroundStyle(Cool.ink)
                .overlay(alignment: .trailing) {
                    Circle().fill(KeTag.champagne).frame(width: 6, height: 6)
                        .offset(x: 18).opacity(focus)
                }
                .overlay(alignment: .bottom) {
                    Text(entry.english).font(KeFont.script(18 * s, .caption)).fixedSize()
                        .foregroundStyle(KeTag.champagne).offset(y: 20 * s).opacity(focus)
                }
                .offset(y: -7 * s * focus)
                .scaleEffect(0.56 + focus * 0.44)
                .blur(radius: max(0, distance - 1) * 0.65)
                .opacity(max(0, min(1 - distance * 0.31, 1.1 * (2.4 - distance))))
                .frame(width: 200 * s, height: max(44, 66 * s))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(distance < 2.4)
        .accessibilityLabel(entry.label + (fresh ? "，有新的" : ""))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("camellia-\(entry.rawValue)")
    }

    /// 他有还没看过的就写一行（以前底下那张卡片），点了直接到那里；没有就是这一格自己的话
    @ViewBuilder private func below(s: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 5 * s) {
            if let event = store.current, store.isNew(event) {
                Button { go(event.entry, fromCard: true) } label: {
                    HStack(spacing: 8) {
                        Text(headline(event)).font(KeFont.title(13 * s, .footnote)).foregroundStyle(Cool.secondary)
                        Image(systemName: "chevron.right").font(KeFont.body(10)).foregroundStyle(KeTag.champagne)
                    }
                    .frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("打开" + event.entry.label)
                .accessibilityIdentifier("camellia-card")
            } else {
                Text(tagline(selected)).font(.custom("NotoSerifSC-Light", size: 12 * s, relativeTo: .footnote)).tracking(0.5).foregroundStyle(Cool.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func headline(_ e: CamelliaEvent) -> String {
        let verb: String
        switch e.entry {
        case .diary: verb = "写下了日记"
        case .dream: verb = "记下了一个梦"
        case .table: verb = "开了一局牌"
        case .moments: verb = "发了一条朋友圈"
        case .memory: verb = "记住了一件事"
        case .drawer: verb = "往抽屉里放了东西"
        case .tarot: verb = "留了一张牌"
        case .meds: verb = "看了看你的药"
        case .wheel: verb = "转了转盘"
        }
        return "柯刚刚" + verb
    }

    // MARK: 动作

    private func refresh(onlyIfStale: Bool = false) async {
        async let ke: Void = store.load(onlyIfStale: onlyIfStale)
        async let meds: Void = book.load()
        _ = await (ke, meds)
    }

    /// 1116：药盒那一瓣不写固定的话，写今天哪顿还没吃（跟原来「我们」页药盒下面那行一样）；都吃了才写那句
    private func tagline(_ entry: CamelliaEntry) -> String {
        guard entry == .meds, let s = book.snapshot, !s.meds.rx.isEmpty else { return entry.tagline }
        let left = (s.meds.order ?? []).filter { !(s.meds.today[$0]?.taken ?? false) }
        return left.first.map { "\($0)的还没吃。" } ?? "今天的药都吃了，乖。"
    }

    private func go(_ entry: CamelliaEntry, fromCard: Bool = false) {
        entering?.cancel()
        diaryFromCard = fromCard && entry == .diary
        store.markSeen(entry)
        open = entry
    }

    @ViewBuilder private func destination(_ entry: CamelliaEntry) -> some View {
        switch entry {
        case .diary: KeDiaryListView(line: line, onClose: { open = nil }, startOnDiary: diaryFromCard)
        case .drawer: KeDrawerPage(line: line) { open = nil }
        case .meds: MedsPage(store: book, paper: Cool.paper, onClose: { open = nil; Task { await book.load() } })
        case .dream: KeDreamListView(line: line) { open = nil }
        case .table: KeCardTable { open = nil }
        case .moments:
            MomentsView(store: moments, line: line)
        case .tarot: TarotView(line: line)
        case .wheel: WheelView { open = nil }
        case .memory:
            MemoryTabView(line: line, onOpenQuote: { quote in open = nil; onOpenQuote(quote) }, onClose: { open = nil })
        }
    }
}

// MARK: - 梦

/// 柯夜里的梦（服务器上 kind = dream 的那几页）。104：按月份分组、左边大大的日子，右上角可以跳到哪个月，好找以前的梦。
struct KeDreamListView: View {
    let line: ChatLine
    var onClose: () -> Void
    @AppStorage(CamelliaPalette.storageKey) private var savedPalette = CamelliaPalette.defaultPalette.rawValue
    @State private var dreams: [RemoteDiary] = []
    @State private var loading = true
    @State private var failed = false
    @State private var reading: RemoteDiary?
    @State private var query = ""
    private var paper: Color { CamelliaPalette.resolve(savedPalette).paper }

    private var shown: [RemoteDiary] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? dreams : dreams.filter { $0.title.localizedCaseInsensitiveContains(q) || $0.content.localizedCaseInsensitiveContains(q) }
    }
    /// [(「2026 · 十月」, 那个月的梦)]，新的月份在上面
    private var months: [(String, [RemoteDiary])] {
        var order: [String] = [], groups: [String: [RemoteDiary]] = [:]
        for d in shown {
            let key = String(d.created_at.prefix(7))
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(d)
        }
        return order.map { (Self.monthTitle($0), groups[$0] ?? []) }
    }

    var body: some View {
        ScrollViewReader { proxy in
            // 136：不再套「我们」小本子的外壳（左上「完成」+ 左对齐大标题），换成跟日记、抽屉一样的顶：
            // 居中「梦 · Rêves」、左上一个小箭头
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Ink.secondary)
                        TextField("搜梦里的东西", text: $query).font(Ink.song(15)).submitLabel(.search)
                        if months.count > 1 {
                            Menu {
                                ForEach(months, id: \.0) { m in Button(m.0) { withAnimation { proxy.scrollTo(m.0, anchor: .top) } } }
                            } label: { Text("跳到…").font(Ink.song(13)).foregroundStyle(Ink.accent).frame(minHeight: 44) }
                        }
                    }
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.92)))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Ink.line.opacity(0.45), lineWidth: 0.7))
                    Text("梦里的事，醒来第一件想告诉你。").font(Ink.song(13)).foregroundStyle(Ink.secondary)
                    if loading && dreams.isEmpty { ProgressView().frame(maxWidth: .infinity).padding(30) }
                    if failed { Button("梦暂时没接上，点这里再试一次") { Task { await load() } }.font(Ink.song(13)) }
                    if !loading && !failed && dreams.isEmpty { Text("柯还没有记下梦。").font(Ink.song(14)) }
                    ForEach(months, id: \.0) { month, list in
                        NotebookSection(title: month, hint: "\(list.count) 个梦") {
                            VStack(spacing: 0) {
                                ForEach(list) { dream in row(dream) }
                            }
                        }
                        .id(month)
                    }
                }
                .padding(.horizontal, 28).padding(.bottom, 48)
            }
            .background(paper.ignoresSafeArea())
            .foregroundStyle(Ink.primary)
        }
        .task { await load() }
        .sheet(item: $reading) { dream in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(Self.dayLine(dream.created_at)).font(.system(size: 12)).foregroundStyle(Ink.secondary)
                        Text(dream.title).font(Ink.song(22))
                        Text(dream.content).font(Ink.song(16)).lineSpacing(9).textSelection(.enabled)
                    }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(Ink.primary)
                .background(paper.ignoresSafeArea())
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("收好") { reading = nil } } }
            }
            .tint(Ink.accent)
        }
    }

    private var header: some View {
        ZStack {
            VStack(spacing: 0) {
                Text("梦").font(Ink.song(20)).tracking(4)
                Text("Rêves").font(Ink.script(18)).foregroundStyle(Ink.secondary).padding(.top, -4)
            }
            HStack {
                Button(action: onClose) { Image(systemName: "chevron.left").font(.system(size: 20, weight: .light)).frame(width: 44, height: 44, alignment: .leading) }
                    .accessibilityLabel("返回").accessibilityIdentifier("dream-close")
                Spacer()
            }
        }
        .padding(.top, 6)
    }

    private func row(_ dream: RemoteDiary) -> some View {
        Button { reading = dream } label: {
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 0) {
                    Text(Self.day(dream.created_at)).font(Ink.latin(26)).monospacedDigit()
                    Text(Self.weekday(dream.created_at)).font(.system(size: 11)).foregroundStyle(Ink.secondary)
                }.frame(width: 40)
                VStack(alignment: .leading, spacing: 5) {
                    Text(dream.title).font(Ink.song(16)).foregroundStyle(Ink.primary)
                    Text(dream.content).font(Ink.song(13.5)).lineSpacing(4).lineLimit(2).foregroundStyle(Ink.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12).contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(Ink.line.opacity(0.5)).frame(height: 0.5) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.dayLine(dream.created_at) + "，" + dream.title)
    }

    @MainActor static var cache: [RemoteDiary] = []
    private func load() async {
        if !Self.cache.isEmpty { dreams = Self.cache; loading = false } else { loading = true }
        failed = false
        defer { loading = false }
        do {
            let rows = try await APIClient(baseURL: line.apiBaseURL).fetchDiaries(query: "", offset: 0, limit: 500)
            dreams = rows.filter { $0.kind == "dream" && !$0.locked_hidden }.sorted { $0.created_at > $1.created_at }
            Self.cache = dreams
        } catch { if dreams.isEmpty { failed = true } }
    }
    private static func monthTitle(_ ym: String) -> String {
        let parts = ym.split(separator: "-")
        guard parts.count == 2, let m = Int(parts[1]) else { return ym }
        let names = ["一月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "十一月", "十二月"]
        return "\(parts[0]) · \(names[max(0, min(11, m - 1))])"
    }
    private static func day(_ at: String) -> String {
        guard at.count >= 10, let d = Int(at.dropFirst(8).prefix(2)) else { return "" }
        return String(d)
    }
    private static func weekday(_ at: String) -> String {
        guard let date = CompanionDate.parse(at) else { return "" }
        return ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][Calendar.current.component(.weekday, from: date) - 1]
    }
    private static func dayLine(_ at: String) -> String {
        guard let date = CompanionDate.parse(at) else { return "" }
        return KeDiaryPage.dateLabel(date, format: "M月d日") + " " + weekday(at) + " 早上醒来"
    }
}
