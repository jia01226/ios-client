import SwiftUI

// 112：聊天页的设置抽屉。聊天页往左划，从右边拉出四分之三宽的纸；左边露出一条变暗的聊天，点它或往右划就收回。
// 11-16 她：不要文绉绉的名字，简单明了；细线分割、组和组之间留白，不加框、不放小图标。
// 首页一列分组（模型 · 主动消息 · 聊天窗口 · 外观 · 工具），每行右边写着现在的值，点进去是那一页。

enum KeSettingsTab: String, CaseIterable, Identifiable {
    /// garden 是首页（名字沿用：聊天页、换窗挑选页都拿它回到首页）
    case garden, model, effort, visits, reach, window, text, bubbles, paper

    var id: String { rawValue }

    var title: String {
        switch self {
        case .garden: return "设置"
        case .model: return "模型"
        case .effort: return "思考深度"
        case .visits: return "主动消息"
        case .reach: return "柯怎么找我"
        case .window: return "聊天窗口"
        case .text: return "字体与字号"
        case .bubbles: return "聊天气泡"
        case .paper: return "主题色"
        }
    }
}

/// 首页「工具」那组、还有几行，打开原来功能区的那些页，原来的功能一个不少。
enum KeDrawerTool {
    case search, dates, fonts, appearance, usage, all, workshop
}

// 原生 Slider 的 onEditingChanged 可能比外层横拖晚一帧，不能用它决定手势归属。
private struct KeDrawerSliderFrames: PreferenceKey {
    static let space = "ke-drawer-overlay"
    static let defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

enum KeDrawerMotion {
    static func animation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.86)
    }
}

// MARK: - 外框：暗条 + 从右边滑进来的纸

/// 127：从聊天页往左拉出抽屉时手指每动一下的距离。单独放一个对象里，只有抽屉外框看着它：
/// 以前放在 ChatView 的 @State 里，拉一下整个聊天页（连同把整段记录重新切成时间线）就重画一遍。
@MainActor
final class KeDrawerPullState: ObservableObject {
    @Published var pull: CGFloat = 0
}

/// 127：抽屉里面那一大块只在开关、换页时才需要重算；外框跟着手动的时候不碰它。
private struct KeDrawerContentHost<Content: View>: View, Equatable {
    let key: AnyHashable
    let content: Content
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.key == rhs.key }
    var body: some View { content }
}

struct KeDrawerOverlay<Content: View>: View {
    @Binding var isOpen: Bool
    /// 从聊天页往左拉出来的距离（手还没松开时跟着手走）
    @ObservedObject var pullState: KeDrawerPullState
    /// 127：里面的内容什么时候需要重算（开关、换页）；其余时候拖动只挪外框
    let contentKey: AnyHashable
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage(CamelliaPalette.storageKey) private var savedPalette = CamelliaPalette.defaultPalette.rawValue
    @State private var closingDrag: CGFloat = 0
    @State private var sliderFrames: [CGRect] = []
    /// 127：抽屉停稳了才换成玻璃；拉出来、滑进滑出的路上是一张实心纸（不让模糊跟着每帧重采样底下的聊天）
    @State private var settled = false

    private var palette: CamelliaPalette { .resolve(savedPalette) }

    var body: some View {
        GeometryReader { geo in
            let width = (geo.size.width * 0.75).rounded()
            let pull = pullState.pull
            let shown = isOpen ? max(0, width - closingDrag) : min(width, max(0, pull))
            let progress = width > 0 ? shown / width : 0
            ZStack(alignment: .trailing) {
                // 12-19：收起、也没在拉的时候整块不要——`accessibilityHidden` 在 iOS 26 上拦不住它
                // 被当成一个盖住整页聊天的按钮（UI 测试点不到 Thinking，旁白也会先摸到它）
                if isOpen || shown > 0 {
                    Ink.primary.opacity(0.22 * progress)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { close() }
                        .allowsHitTesting(isOpen)
                        .accessibilityElement()
                        .accessibilityLabel("收起设置，回到聊天")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { close() }
                        .accessibilityHidden(!isOpen)
                }

                // 一直留在层级里，只是推到屏幕外：这样收回时也有滑出去的动画。
                KeDrawerContentHost(key: contentKey, content: content())
                    .equatable()
                    .frame(width: width)
                    .frame(maxHeight: .infinity)
                    // 11-19 她：「退出设置的时候字会闪过」——以前一往右划就从玻璃一下子换成实心纸，背景一亮、字跟着一闪。
                    // 停稳以后一路是玻璃，收回去、滑出屏幕了才换回纸（拉出来的路上照旧是纸，不让模糊跟着每帧重算）
                    .background { panelBackground(glass: settled).ignoresSafeArea() }
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(Ink.line.opacity(0.35))
                            .frame(width: 0.7)
                            .ignoresSafeArea()
                    }
                    // 127：原来整块抽屉挂一个半径 18 的 .shadow（要按里面所有字和图的轮廓每帧离屏算），
                    // 换成贴在左边的一条渐变，样子差不多，是静止的
                    .background(alignment: .leading) {
                        LinearGradient(colors: [.clear, Ink.primary.opacity(0.08)], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 16)
                            .offset(x: -16)
                            .opacity(progress)
                            .ignoresSafeArea()
                            .allowsHitTesting(false)
                    }
                    .offset(x: width - shown)
                    .allowsHitTesting(isOpen)
                    .accessibilityHidden(!isOpen)
                    .accessibilityAddTraits(.isModal)
                    .accessibilityAction(.escape) { close() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            .coordinateSpace(name: KeDrawerSliderFrames.space)
            .onPreferenceChange(KeDrawerSliderFrames.self) { sliderFrames = $0 }
            .simultaneousGesture(closeGesture(width: width))
        }
        .task(id: isOpen) {
            guard isOpen else {
                // 等收回的弹簧走完（0.38 秒）再换回纸
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 450))
                guard !Task.isCancelled else { return }
                settled = false
                return
            }
            // 弹簧 0.38 秒，等它停稳再换玻璃
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 450))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { settled = true }
        }
    }

    @ViewBuilder
    private func panelBackground(glass: Bool) -> some View {
        // 117：抽屉也是那块玻璃；上面字多，纸色垫厚一点
        ZStack {
            if glass {
                KeGlass(shape: Rectangle(), minPaper: 0.72, native: true)
                    .transition(.identity)
            }
            palette.paper.opacity(glass ? 0 : 1)
        }
        // 停稳后纸淡出、露出玻璃；一收回（或往右拖）立刻是整张纸，不跟着收回的弹簧慢慢变，免得半透一下
        .transaction(value: glass) { transaction in
            if !glass { transaction.animation = nil }
        }
    }

    /// 只看起点：从滑杆起手，拖出轨道也不能带走面板；从别处起手仍能正常右划。
    private func closeGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .named(KeDrawerSliderFrames.space))
            .onChanged { value in
                guard isOpen else { return }
                if closingDrag == 0, sliderFrames.contains(where: { $0.contains(value.startLocation) }) { return }
                let dx = value.translation.width, dy = value.translation.height
                guard dx > 0, abs(dx) > abs(dy) * 1.2 else { return }
                closingDrag = dx
            }
            .onEnded { value in
                guard isOpen else { return }
                let shouldClose = closingDrag > 0
                    && (closingDrag > width * 0.32 || value.predictedEndTranslation.width > width * 0.7)
                withAnimation(KeDrawerMotion.animation(reduceMotion: reduceMotion)) {
                    closingDrag = 0
                    if shouldClose { isOpen = false }
                }
            }
    }

    private func close() {
        withAnimation(KeDrawerMotion.animation(reduceMotion: reduceMotion)) {
            closingDrag = 0
            isOpen = false
        }
    }
}

// MARK: - 抽屉里面

struct KeSettingsDrawer: View {
    let isOpen: Bool
    @ObservedObject var vm: ChatViewModel
    @ObservedObject var store: KeWindowStore
    @Binding var page: KeSettingsTab
    let onClose: () -> Void
    let onOpenTool: (KeDrawerTool) -> Void
    let onStartPick: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if page == .garden {
                        KeSettingsHome(vm: vm, store: store, onPick: go, onOpenTool: onOpenTool, onStartPick: onStartPick)
                    } else {
                        Text(page.title)
                            .font(Ink.song(24))
                            .tracking(2)
                            .foregroundStyle(Ink.primary)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.bottom, 18)
                        pageContent
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
            .id(page)
            .frame(maxHeight: .infinity)
        }
        .task(id: isOpen) {
            guard isOpen else { return }
            // 127：等抽屉滑完再去读。读回来会让整个聊天页重画，赶在滑的路上就是一卡
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            await store.loadWindow()
        }
    }

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .garden: EmptyView()
        case .model: KeModelPage(vm: vm, store: store)
        case .reach: KeReachPage(store: store)
        case .effort: KeEffortPage(store: store, nextKe: vm.selectedModel == "next-ke")
        case .visits: KeVisitsPage(store: store)
        case .window: KeWindowPage(store: store, onStartPick: onStartPick)
        case .text: KeTextPage(onOpenTool: onOpenTool)
        case .bubbles: KeBubblePage()
        case .paper: KePaperPage()
        }
    }

    private func go(_ next: KeSettingsTab) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { page = next }
    }

    private var header: some View {
        HStack {
            Button { go(.garden) } label: {
                HStack(spacing: 3) {
                    Image(systemName: "chevron.left").font(.system(size: 12))
                    Text("设置")
                }
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(page == .garden ? 0 : 1)
            .disabled(page == .garden)
            .accessibilityLabel("回到设置")
            .accessibilityHidden(page == .garden)

            Spacer()

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .regular))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("收起设置")
        }
        .font(.system(size: 13))
        .foregroundStyle(Ink.secondary)
        .padding(.leading, 15)
        .padding(.trailing, 6)
        .padding(.top, 4)
    }
}

// MARK: - 首页：柯 + 五组

struct KeSettingsHome: View {
    @EnvironmentObject private var theme: Theme
    @ObservedObject var vm: ChatViewModel
    @ObservedObject var store: KeWindowStore
    let onPick: (KeSettingsTab) -> Void
    let onOpenTool: (KeDrawerTool) -> Void
    let onStartPick: () -> Void

    @AppStorage(CamelliaPalette.storageKey) private var savedPalette = CamelliaPalette.defaultPalette.rawValue
    @AppStorage(KeVoiceBubbles.storageKey) private var voiceBubbles = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("设置")
                .font(Ink.song(26))
                .tracking(3)
                .foregroundStyle(Ink.primary)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 14)

            profile

            // 12-12 她：新柯和旧柯分开——新柯不走长窗、能翻旧账；旧柯走长窗，模型随便挑
            KeSettingsGroup("和谁说话") {
                whoPicker
                if isNextKe {
                    KeSettingsRow(title: "模型", value: nextKeModelName, id: "settings-row-model") { onPick(.model) }
                } else {
                    KeSettingsRow(title: "模型", value: modelName, id: "settings-row-model") { onPick(.model) }
                }
                // 11-28：额度挪到顶上粉卡里
                KeSettingsRow(title: "思考深度", value: isNextKe ? store.settings?.nextEffortLevel?.title : store.settings?.effortLevel?.title,
                              last: !isNextKe, id: "settings-row-effort") { onPick(.effort) }
                // 12-16 她：新柯两档，她自己切。开＝深聊（放开讲、讲透），关＝日常（短短的）。聊天里发「深聊」「日常」也能切
                if isNextKe, let settings = store.settings {
                    KeSettingsToggleRow(title: "深聊", isOn: Binding(
                        get: { store.settings?.isDeepTalk ?? settings.isDeepTalk },
                        set: { on in
                            let mode = on ? "deep" : "chat"
                            store.change(\.talkMode, to: mode, key: "talk_mode", wire: mode)
                        }
                    ), last: true)
                    .accessibilityIdentifier("settings-row-talk-mode")
                }
            }

            // 12-23 她：柯发不发语音条，她这边开关
            KeSettingsGroup("语音") {
                KeSettingsToggleRow(title: "柯发语音条", isOn: $voiceBubbles, last: true)
            }

            KeSettingsGroup("主动消息") {
                if let settings = store.settings {
                    KeSettingsToggleRow(title: "柯会主动找我", isOn: Binding(
                        get: { store.settings?.proactiveOn ?? settings.proactiveOn },
                        set: { store.change(\.proactiveOn, to: $0, key: "proactive_on", wire: $0) }
                    ))
                }
                KeSettingsRow(title: "柯怎么找我", value: store.settings.map(reachSummary),
                              id: "settings-row-reach") { onPick(.reach) }
                KeSettingsRow(title: "免打扰时段", value: store.settings.map { quiet($0.quietWeekday) },
                              id: "settings-row-quiet") { onPick(.visits) }
                KeSettingsRow(title: "夜间消息间隔", value: store.settings.map { "\($0.nightGap) 分钟" },
                              id: "settings-row-night-gap") { onPick(.visits) }
                KeSettingsRow(title: "小红书分享", value: store.settings.map { $0.xhsPerDay == 0 ? "不分享" : "每天 \($0.xhsPerDay) 次" },
                              last: true, id: "settings-row-xhs") { onPick(.visits) }
            }

            // 12-12 她：新柯没有窗口，这一组只给旧柯
            if !isNextKe {
            KeSettingsGroup("聊天窗口") {
                // 11-28：窗口用量挪到顶上粉卡里
                KeSettingsRow(title: "清理窗口", id: "settings-row-wash") { onPick(.window) }
                KeSettingsRow(title: "换新窗口", id: "settings-row-rotate", action: onStartPick)
                KeSettingsRow(title: "已固定的对话", value: store.window.map { "\($0.pins.count) 段" },
                              last: true, id: "settings-row-pins") { onPick(.window) }
            }
            }

            KeSettingsGroup("外观") {
                KeSettingsRow(title: "主题色", value: CamelliaPalette.resolve(savedPalette).label,
                              id: "settings-row-paper") { onPick(.paper) }
                KeSettingsRow(title: "字体与字号", value: "\(Int(theme.chatFontSize))",
                              id: "settings-row-text") { onPick(.text) }
                KeSettingsRow(title: "聊天气泡", id: "settings-row-bubbles") { onPick(.bubbles) }
                KeSettingsRow(title: "聊天背景", last: true, id: "settings-row-wallpaper") { onOpenTool(.appearance) }
            }

            KeSettingsGroup("工具") {
                KeSettingsRow(title: "搜索聊天记录", id: "settings-row-search") { onOpenTool(.search) }
                // 11-17 她：「工坊和这个用不上，更多聊天工具是重合的」——两行都拿掉
                KeSettingsRow(title: "按日期查找", last: true, id: "settings-row-dates") { onOpenTool(.dates) }
            }

            // 12-12 她：「今天别找我」放最底下；开了到明天早上 8:30 自动关
            if let settings = store.settings {
                KeSettingsToggleRow(title: "今天别找我", isOn: Binding(
                    get: { store.settings?.isPaused ?? settings.isPaused },
                    set: { on in
                        let until = on ? Self.tomorrowMorning() : ""
                        store.change(\.pauseUntil, to: until, key: "pause_until", wire: until)
                    }
                ))
                .padding(.top, 32)
                if settings.isPaused {
                    Text("明天早上 8:30 自动打开")
                        .font(KeFont.body(12))
                        .foregroundStyle(KeColor.inkSoft)
                }
            }

            Text("向右划收回")
                .font(.system(size: 11))
                .foregroundStyle(Ink.secondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 30)
        }
        .task { await vm.loadModelSettings() }
        .task { await store.loadSettings() }
    }

    /// 柯：头像、名字、现在用的哪个模型。点进去换模型。
    /// 11-28 她要的样子：一整块淡粉卡——上面素头像「柯」+ 模型，下面两块白：本期额度、聊天窗口，各一根小进度条
    private var profile: some View {
        VStack(spacing: 14) {
            Button { onPick(.model) } label: {
                HStack(spacing: 14) {
                    Text("柯").font(KeFont.title(24)).foregroundStyle(KeColor.accentText)
                        .frame(width: 56, height: 56).background(Circle().fill(Color.white))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("柯").font(KeFont.title(20)).foregroundStyle(KeColor.ink)
                        Text(modelName ?? "还没读到模型").font(KeFont.body(13)).foregroundStyle(KeColor.inkSoft).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    KeSettingsChevron()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings-profile")
            // 12-12 她：新柯没有窗口，就不放聊天窗口那格；两格并排时一样高，不要一高一矮
            if isNextKe {
                Button { onOpenTool(.usage) } label: { quotaTile(wide: true) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings-row-quota")
            } else {
                HStack(alignment: .top, spacing: 12) {
                    Button { onOpenTool(.usage) } label: { quotaTile(wide: false) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("settings-row-quota")
                    Button { onPick(.window) } label: {
                        meterTile(title: "聊天窗口", badge: (windowFill ?? 0) >= 0.75 ? "快满了" : nil,
                                  value: windowValue, fill: windowFill, tint: KeColor.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings-row-window")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(KeColor.accent.opacity(0.3)))
        .padding(.bottom, 8)
    }

    private var windowValue: Text {
        guard let w = store.window else { return Text("—").font(KeFont.body(20, .semibold)) }
        return Text(KeWindowFormat.wan(w.contextTokens).replacingOccurrences(of: " 万", with: "").replacingOccurrences(of: "万", with: ""))
            .font(KeFont.body(20, .semibold)).foregroundColor(KeColor.ink)
            + Text(" / \(KeWindowFormat.wan(w.rotateAt))").font(KeFont.body(12)).foregroundColor(KeColor.inkSoft)
    }

    private func meterTile(title: String, badge: String?, value: Text, fill: Double?, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(KeFont.body(12)).foregroundStyle(KeColor.inkSoft)
                Spacer(minLength: 4)
                if let badge {
                    Text(badge).font(KeFont.body(11)).foregroundStyle(tint)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 6).fill(tint.opacity(0.12)))
                }
            }
            value.lineLimit(1).minimumScaleFactor(0.7)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(KeColor.line)
                    Capsule().fill(tint).frame(width: g.size.width * (fill ?? 0))
                }
            }
            .frame(height: 5)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
        .contentShape(Rectangle())
    }

    private var selectedOption: ChatModelOption? {
        vm.modelOptions.first { $0.id == vm.selectedModel }
    }

    private var modelName: String? {
        selectedOption?.displayName ?? vm.selectedModel
    }

    // 新柯与旧柯分开：切换模型后立即切换额度；没有该号数据时绝不借用其他号。
    private var quota: ChatModelQuotaGroup? {
        let groups = vm.modelQuotaCatalog?.groups ?? []
        if isNextKe {
            guard let group = ChatModelSection.nextAccountID(store.settings?.nextModel ?? "") else { return nil }
            return groups.first { ChatModelSection.normalizedGroup($0.id) == group }
        }
        if let route = vm.modelQuotaCatalog?.currentRouteGroup, !route.isEmpty,
           ChatModelSection.normalizedGroup(route) != "claude_4",
           let hit = groups.first(where: { ChatModelSection.normalizedGroup($0.id) == ChatModelSection.normalizedGroup(route) }) {
            return hit
        }
        guard let option = selectedOption else { return nil }
        return groups.first { ChatModelSection.normalizedGroup($0.id) == ChatModelSection.sectionID(for: option) }
    }

    private var isNextKe: Bool { vm.selectedModel == "next-ke" }

    private var quotaTitle: String {
        var parts = ["额度"]
        if isNextKe, let group = ChatModelSection.nextAccountID(store.settings?.nextModel ?? ""), group.hasPrefix("claude_") {
            parts.append("Claude \(group.dropFirst(7))号")
        }
        if let plan = quotaPlan, !plan.isEmpty { parts.append(plan) }
        if quota?.stale == true || vm.modelQuotaError != nil { parts.append("上次数据") }
        return parts.joined(separator: " · ")
    }

    /// 新柯自己挑的模型名（没挑过是服务器默认的 Opus 4.6）
    private var nextKeModelName: String {
        let id = store.settings?.nextModel ?? ""
        let pick = id.isEmpty ? KeModelPage.nextDefaultModel : id
        return (vm.modelOptions.first { $0.id == pick }?.displayName ?? (id.isEmpty ? "DeepSeek V4 Pro" : id))
            .replacingOccurrences(of: " · 订阅", with: "")
    }

    @AppStorage("ke.oldKe.lastModel") private var lastOldModel = ""

    private var whoPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                whoChip("新柯", on: isNextKe) {
                    if let current = vm.selectedModel, current != "next-ke" { lastOldModel = current }
                    Task { await vm.selectModel("next-ke") }
                }
                whoChip("旧柯", on: !isNextKe) {
                    let fallback = vm.modelOptions.first { $0.id != "next-ke" && $0.isAvailable }?.id
                    let target = vm.modelOptions.contains { $0.id == lastOldModel } ? lastOldModel : fallback
                    if let target { Task { await vm.selectModel(target) } }
                }
            }
            .padding(4)
            .background(Capsule().fill(KeColor.accentSoft))
            Text(isNextKe ? "不走长窗 · 原文全存，能翻旧账" : "走长窗 · 一直开着，记得刚才")
                .font(KeFont.body(12))
                .foregroundStyle(KeColor.accentText)
        }
        .padding(.top, 8).padding(.bottom, 4)
        .disabled(vm.isSelectingModel)
        .accessibilityIdentifier("settings-who")
    }

    private func whoChip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: { if !on { action() } }) {
            Text(title)
                .font(KeFont.body(15, on ? .semibold : .regular))
                .foregroundStyle(on ? KeColor.buttonText : KeColor.inkSoft)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(Capsule().fill(on ? KeColor.accent : Color.clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// 12-12 她：额度照 Claude 自己的用量页那样，5 小时、这一周分两行，各一根细条
    private func quotaTile(wide: Bool) -> some View {
        let windows = Array((quota?.windows ?? []).filter { $0.usedPercent != nil }.prefix(2))
        return VStack(alignment: .leading, spacing: 8) {
            Text(quotaTitle)
                .font(KeFont.body(12)).foregroundStyle(KeColor.inkSoft)
            if windows.isEmpty {
                Text(quota?.compactRemainingText ?? "—").font(KeFont.body(20, .semibold))
                    .foregroundStyle(quota?.isRunningLow == true ? Ink.negative : KeColor.ink)
                bar(quotaFill)
            } else if wide {
                // 宽的时候 5 小时和这一周左右并排，两边一样宽
                HStack(alignment: .top, spacing: 16) {
                    ForEach(Array(windows.enumerated()), id: \.offset) { _, w in quotaWindow(w) }
                }
            } else {
                ForEach(Array(windows.enumerated()), id: \.offset) { _, w in quotaWindow(w) }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func quotaWindow(_ w: ChatModelQuotaWindow) -> some View {
        let used = Int(min(100, max(0, w.usedPercent ?? 0)).rounded())
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(windowName(w)).font(KeFont.body(13)).foregroundStyle(KeColor.ink)
                Spacer(minLength: 4)
                Text("剩 \(100 - used)%").font(KeFont.body(13, .semibold)).monospacedDigit()
                    .foregroundStyle(used >= 90 ? Ink.negative : KeColor.ink)
            }
            bar(Double(100 - used) / 100)
            Text(w.resetAt.flatMap(shortReset) ?? " ").font(KeFont.body(11)).foregroundStyle(KeColor.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 卡片窄，跨天的只写日子：「18:30 恢复」「12月19日恢复」
    private func shortReset(_ epoch: TimeInterval) -> String? {
        guard epoch > 0 else { return nil }
        let date = Date(timeIntervalSince1970: epoch)
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm 恢复" : "M月d日恢复"
        return f.string(from: date)
    }

    private var quotaPlan: String? {
        guard let quota else { return nil }
        let id = ChatModelSection.normalizedGroup(quota.id)
        return ChatModelSection.make(options: vm.modelOptions, groups: vm.modelGroups)
            .first { $0.id == id }?.plan
    }

    private func windowName(_ w: ChatModelQuotaWindow) -> String {
        if w.kind == "session" { return "5 小时" }
        if w.kind == "week" { return "这一周" }
        return (w.windowMinutes ?? 0) >= 1440 ? "这一周" : "5 小时"
    }

    private func bar(_ fill: Double?) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(KeColor.line)
                Capsule().fill(KeColor.accent).frame(width: g.size.width * min(1, max(0, fill ?? 0)))
            }
        }
        .frame(height: 4)
    }

    private var windowUsage: String? {
        store.window.map { "\(KeWindowFormat.wan($0.contextTokens)) / \(KeWindowFormat.wan($0.rotateAt))" }
    }

    private var quotaFill: Double? {
        guard let quota else { return nil }
        if quota.status == "cooldown" { return 0 }
        return quota.tightestRemainingPercent.map { min(1, max(0, Double($0) / 100)) }
    }

    private var windowFill: Double? {
        store.window.map { min(1, Double($0.contextTokens) / Double(max($0.rotateAt, 1))) }
    }

    private func reachSummary(_ s: KeProactiveSettings) -> String {
        switch s.reachMode {
        case "slots": return "只在我挑的时段"
        case "mixed": return "\(s.slots.filter(\.on).count) 个时段"
        default: return "柯自己决定"
        }
    }

    /// 明天早上 8:30（北京时间），服务器按这个时刻解开
    static func tomorrowMorning() -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        let at = cal.date(bySettingHour: 8, minute: 30, second: 0, of: tomorrow) ?? tomorrow
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = cal.timeZone
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: at)
    }

    /// 「23:00-08:30」写成「23:00 – 08:30」
    private func quiet(_ range: String) -> String {
        KeQuietRange(range).map { _ in range.replacingOccurrences(of: "-", with: " – ") } ?? range
    }
}

// MARK: - 首页的零件：一组、一行、细线

struct KeSettingsGroup<Rows: View>: View {
    let title: String
    let rows: Rows

    init(_ title: String, @ViewBuilder rows: () -> Rows) {
        self.title = title
        self.rows = rows()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(Ink.song(12))
                .tracking(2)
                .foregroundStyle(Ink.secondary)
                .padding(.top, 30)
                .padding(.bottom, 2)
                .accessibilityAddTraits(.isHeader)
            rows
        }
    }
}

/// 一行：名字 · 现在的值 · 小箭头。最后一行不画线，靠下面的留白收住。
struct KeSettingsRow: View {
    let title: String
    var value: String?
    var valueTint: Color?
    /// 窗口用量那行底下的一条细进度
    var progress: Double?
    var last = false
    var id: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(Ink.song(15))
                        .foregroundStyle(Ink.primary)
                    Spacer(minLength: 8)
                    if let value {
                        Text(value)
                            .font(Ink.latin(13))
                            .monospacedDigit()
                            .foregroundStyle(valueTint ?? Ink.secondary)
                            .lineLimit(1)
                    }
                    KeSettingsChevron()
                }
                if let progress {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Ink.track)
                            Capsule().fill(Ink.accent.opacity(0.7)).frame(width: geo.size.width * progress)
                        }
                    }
                    .frame(height: 2)
                    .padding(.trailing, 18)
                    .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 13)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { if !last { KeSettingsLine() } }
        .accessibilityIdentifier(id ?? "settings-row-\(title)")
    }
}

struct KeSettingsToggleRow: View {
    let title: String
    @Binding var isOn: Bool
    var last = false

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title)
                .font(Ink.song(15))
                .foregroundStyle(Ink.primary)
        }
        .tint(Ink.accent)
        .padding(.vertical, 8)
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) { if !last { KeSettingsLine() } }
    }
}

struct KeSettingsLine: View {
    var body: some View {
        Rectangle()
            .fill(Ink.line.opacity(0.35))
            .frame(height: 0.5)
            .accessibilityHidden(true)
    }
}

struct KeSettingsChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 11, weight: .light))
            .foregroundStyle(Ink.secondary.opacity(0.7))
            .accessibilityHidden(true)
    }
}

// MARK: - 主题色：五款纸色

struct KePaperPage: View {
    @AppStorage(CamelliaPalette.storageKey) private var savedPalette = CamelliaPalette.defaultPalette.rawValue
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(CamelliaPalette.allCases) { palette in
                    let selected = CamelliaPalette.resolve(savedPalette) == palette
                    Button { savedPalette = palette.rawValue } label: {
                        VStack(alignment: .leading) {
                            Text(palette.label)
                                .font(Ink.song(18))
                                .foregroundStyle(Ink.primary)
                            Spacer(minLength: 18)
                            Text(palette.rawValue.capitalized)
                                .font(Ink.script(16))
                                .foregroundStyle(Ink.secondary)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, minHeight: 108, alignment: .leading)
                        .background(palette.paper, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(selected ? Ink.accent : Ink.line, lineWidth: selected ? 1.6 : 0.8)
                        }
                        .overlay(alignment: .topTrailing) {
                            if selected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Ink.accent)
                                    .padding(10)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(palette.label)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            KeGlassPicker()
            Text("把喜欢的纸色，铺进每一个角落。")
                .font(Ink.song(15))
                .foregroundStyle(Ink.primary)
            KeDrawerHint("点一款，【我们】、设置和这里的纸一起换色。")
        }
    }
}

// MARK: - 小零件

struct KeDrawerHint: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(Ink.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct KeDrawerSectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(Ink.song(17))
            .foregroundStyle(Ink.primary)
            .padding(.top, 10)
            .accessibilityAddTraits(.isHeader)
    }
}

struct KeDrawerSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double?
    let valueText: String
    var dragPreview: GestureState<Double?>?
    @Environment(\.layoutDirection) private var direction

    // 按触点而不是相对位移选档，直接点轨道也能选。两端给滑块各留半个把手。
    private func position(_ x: CGFloat, width: CGFloat) -> Double {
        let inset = min(18, width / 4)
        let fraction = min(1, max(0, (x - inset) / max(1, width - 2 * inset)))
        let progress = direction == .rightToLeft ? 1 - fraction : fraction
        let delta = Double(progress) * (range.upperBound - range.lowerBound)
        let offset = step.map { (delta / $0).rounded() * $0 } ?? delta
        return min(range.upperBound, range.lowerBound + offset)
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(valueText).monospacedDigit()
            }
            .font(.system(size: 13))
            .foregroundStyle(Ink.secondary)
            Group {
                if let step {
                    Slider(value: $value, in: range, step: step)
                } else {
                    Slider(value: $value, in: range)
                }
            }
            .frame(minHeight: 44)
            .background {
                GeometryReader { geo in
                    Color.clear.preference(key: KeDrawerSliderFrames.self, value: [
                        geo.frame(in: .named(KeDrawerSliderFrames.space)).insetBy(dx: -12, dy: -8)
                    ])
                }
            }
            .overlay {
                if let dragPreview {
                    // 只接管直接触摸，保留系统滑杆的旁白与键盘调节。取消手势时草稿自动复位。
                    GeometryReader { geo in
                        Color.clear.contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0)
                                .updating(dragPreview) { drag, draft, _ in
                                    draft = position(drag.location.x, width: geo.size.width)
                                }
                                .onEnded { drag in
                                    let result = position(drag.location.x, width: geo.size.width)
                                    value = result
                                })
                            .accessibilityHidden(true)
                    }
                }
            }
            .tint(Ink.accent)
            .accessibilityLabel(title)
            .accessibilityValue(valueText)
        }
    }
}

/// 抽屉里的两种按钮：描边的、实心的。
struct KeDrawerButtonStyle: ButtonStyle {
    var solid = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Ink.song(15))
            .foregroundStyle(solid ? CamelliaPalette.white.paper : Ink.primary)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(solid ? Ink.accent : Color.clear)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Ink.accent.opacity(solid ? 0 : 0.7), lineWidth: 0.8)
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
            .contentShape(Rectangle())
    }
}

// MARK: - 电话还没接上：一张小卡

struct KeCallPlaceholderCard: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(CamelliaPalette.storageKey) private var savedPalette = CamelliaPalette.defaultPalette.rawValue

    var body: some View {
        VStack(spacing: 12) {
            Text("电话功能准备中")
                .font(Ink.song(20))
                .foregroundStyle(Ink.primary)
                .accessibilityAddTraits(.isHeader)
            Text("One day, hear your voice.")
                .font(Ink.script(22))
                .foregroundStyle(Ink.secondary)
            Text("以后可以在这里和柯打电话。现在还没接上，不会拨出去。")
                .font(.system(size: 14))
                .foregroundStyle(Ink.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("知道了") { dismiss() }
                .buttonStyle(KeDrawerButtonStyle(solid: true))
                .padding(.top, 6)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CamelliaPalette.resolve(savedPalette).paper.ignoresSafeArea())
    }
}
