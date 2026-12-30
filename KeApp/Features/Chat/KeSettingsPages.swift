import SwiftUI

// 11-16：设置首页（KeSettingsDrawer.swift）点进来的几页——模型、思考深度、字体与字号、聊天气泡、主动消息、聊天窗口。
// 主题色在 KeSettingsDrawer.swift。

// MARK: - 模型（各号带额度）

struct KeModelAccount: Identifiable {
    let id: String
    let title: String
    let section: ChatModelSection?
    let options: [ChatModelOption]
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

struct KeModelPage: View {
    @ObservedObject var vm: ChatViewModel
    @ObservedObject var store: KeWindowStore

    /// 12-12：选的是新柯时，这页挑的是新柯自己的模型（存在 /api/ke/settings 的 next_model），可选 Claude 1/4 号、GPT 和 DeepSeek
    private var nextKe: Bool { vm.selectedModel == "next-ke" }
    static let nextDefaultModel = "deepseek-v4-pro"
    private var nextPicked: String {
        let v = store.settings?.nextModel ?? ""
        return v.isEmpty ? Self.nextDefaultModel : v
    }
    func isPicked(_ id: String) -> Bool { nextKe ? nextPicked == id : vm.selectedModel == id }
    func pick(_ id: String) {
        if nextKe {
            store.change(\.nextModel, to: id, key: "next_model", wire: id)
        } else {
            Task { await vm.selectModel(id) }
        }
    }

    var body: some View {
        models
            .task { await store.loadSettings() }
            .task {
                // 124：一打开就把各号额度也读上（30 秒内读过就用现成的），不用干等一分钟
                await vm.loadModelSettings()
                // 123 她：额度要「实时」，跟 Claude 自己的用量页一样。这页开着就刷，关了就停。
                // 138：一分钟一刷还是嫌慢，改成 20 秒（服务器那边也只记 20 秒）
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(20))
                    guard !Task.isCancelled else { return }
                    await vm.loadModelQuotas(force: true)
                }
            }
    }

    // MARK: 模型

    private var sections: [ChatModelSection] {
        ChatModelSection.make(options: vm.modelOptions, groups: vm.modelGroups)
    }

    private var selectedName: String {
        if nextKe {
            let name = vm.modelOptions.first { $0.id == nextPicked }?.displayName
                ?? (nextPicked == Self.nextDefaultModel ? "DeepSeek V4 Pro" : nextPicked)
            return "新柯 · " + name.replacingOccurrences(of: " · 订阅", with: "")
        }
        return vm.modelOptions.first { $0.id == vm.selectedModel }?.displayName ?? vm.selectedModel ?? "还没读到"
    }

    // 12-12 她：「模型选择太长了，我想做折叠的那种」——每个号收成一行（名字 · 邮箱 · 额度），
    // 点开才看到模型；一打开只展开现在用的那个号。最上面一排「常用」，长按模型加进来。
    @State private var expanded: Set<String> = []
    @State private var didAutoExpand = false
    @AppStorage("ke.model.favorites") private var favoritesRaw = ""

    private var favorites: [String] { favoritesRaw.split(separator: "\n").map(String.init) }

    private func toggleFavorite(_ id: String) {
        var list = favorites
        if let i = list.firstIndex(of: id) { list.remove(at: i) } else { list.append(id) }
        favoritesRaw = list.joined(separator: "\n")
    }

    /// 一个号一组。GPT 两个号、GLM 原来混在一个「GPT」里，这里按型号前缀拆开。
    var accounts: [KeModelAccount] {
        var result: [KeModelAccount] = []
        for section in sections where section.id != "next_ke" && !(["gpt_1", "gpt_2"].contains(section.id) && section.options.isEmpty) {
            if section.id == "gpt" {
                let glm = section.options.filter { $0.id.lowercased().contains("glm") }
                let gpt = section.options.filter { !$0.id.lowercased().contains("glm") }
                // 2 号的型号前缀是 codex2-subscription:（服务器 12-11 定的）
                let isTwo: (ChatModelOption) -> Bool = { $0.id.lowercased().hasPrefix("codex2") }
                let two = gpt.filter(isTwo)
                let one = gpt.filter { !isTwo($0) }
                // 12-12：服务器给 GPT 两个号也带了邮箱和套餐（codex_subscription / _2 两组）
                // 服务器只给一组 GPT 元数据时，邮箱和套餐就在 gpt 这一栏上
                let meta1 = sections.first { $0.id == "gpt_1" } ?? section
                let meta2 = sections.first { $0.id == "gpt_2" }
                if !one.isEmpty { result.append(.init(id: "gpt_1", title: "GPT 1号", section: meta1, options: one)) }
                if !two.isEmpty { result.append(.init(id: "gpt_2", title: "GPT 2号", section: meta2, options: two)) }
                if !glm.isEmpty { result.append(.init(id: "glm", title: "GLM", section: nil, options: glm)) }
            } else {
                let title = section.id.hasPrefix("claude_")
                    ? "Claude \(section.id.dropFirst(7))号"
                    : section.id == "deepseek" ? "DeepSeek" : section.title
                // 12-12 她：「我不用 son」——Claude 的号只留 Opus 和 Fable
                let options = section.id.hasPrefix("claude_")
                    ? section.options.filter { o in
                        let name = (o.label ?? o.id).lowercased()
                        return name.contains("opus") || name.contains("fable")
                    }
                    : section.options
                result.append(.init(id: section.id, title: title, section: section, options: options))
            }
        }
        if nextKe {
            return result.filter { ["claude_1", "claude_4", "gpt_1", "gpt_2", "deepseek"].contains($0.id) }
        }
        return result.filter { $0.id != "claude_4" }
    }

    @ViewBuilder
    private var models: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("现在：\(selectedName)")
                .font(KeFont.body(15, .medium))
                .foregroundStyle(KeColor.ink)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(KeColor.accentSoft))
                .accessibilityIdentifier("drawer-current-model")

            if vm.isLoadingModels && vm.modelOptions.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在读取可用模型…")
                }
                .font(.system(size: 12))
                .foregroundStyle(Ink.secondary)
                .padding(.top, 16)
            } else if let error = vm.modelError, vm.modelOptions.isEmpty {
                KeDrawerHint(error).padding(.top, 16)
                Button("再试一次") { Task { await vm.loadModels(force: true) } }
                    .buttonStyle(KeDrawerButtonStyle())
            } else {
                if let error = vm.modelError { KeDrawerHint("刚才没换成：\(error)").padding(.top, 8) }
                let favs = favorites.compactMap { id in vm.modelOptions.first { $0.id == id } }
                    .filter { nextKe || ChatModelSection.sectionID(for: $0) != "claude_4" }
                if !favs.isEmpty {
                    sectionLabel("常用")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(favs) { option in
                                let on = isPicked(option.id)
                                Button { pick(option.id) } label: {
                                    Text(option.displayName)
                                        .font(KeFont.body(13, on ? .semibold : .regular))
                                        .foregroundStyle(on ? KeColor.buttonText : KeColor.accentText)
                                        .padding(.horizontal, 12).padding(.vertical, 6)
                                        .background(Capsule().fill(on ? KeColor.accent : KeColor.accentSoft))
                                }
                                .buttonStyle(.plain)
                                .contextMenu { Button("从常用拿掉") { toggleFavorite(option.id) } }
                            }
                        }
                    }
                }
                sectionLabel("账号")
                ForEach(accounts) { account in
                    accountGroup(account)
                }
            }
        }
        .onAppear(perform: autoExpand)
        .onChange(of: vm.modelOptions) { autoExpand() }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(KeFont.body(12))
            .tracking(1)
            .foregroundStyle(KeColor.inkSoft)
            .padding(.top, 24).padding(.bottom, 4)
    }

    private func autoExpand() {
        guard !didAutoExpand, let current = nextKe ? nextPicked : vm.selectedModel,
              let hit = accounts.first(where: { $0.options.contains { $0.id == current } }) else { return }
        expanded.insert(hit.id)
        didAutoExpand = true
    }

    private func accountGroup(_ account: KeModelAccount) -> some View {
        let open = expanded.contains(account.id)
        let quota = quotaGroup(account.id)
        let notReady = account.options.isEmpty
        let isPro4 = account.id == "claude_4"
        let status = notReady ? (account.section?.statusMessage ?? "尚未接入") : (isPro4
            ? pro4Status(quota) : headerQuota(quota, count: account.options.count))
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                guard !notReady else { return }
                withAnimation(.easeOut(duration: 0.2)) {
                    if open { expanded.remove(account.id) } else { expanded.insert(account.id) }
                }
            } label: {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text([account.title, account.section?.plan].compactMap { $0 }.joined(separator: " · "))
                            .font(KeFont.body(16, .medium))
                            .foregroundStyle(KeColor.ink)
                        if let email = account.section?.email, !email.isEmpty {
                            Text(email).font(KeFont.body(12)).foregroundStyle(KeColor.inkSoft).lineLimit(1)
                        }
                        Text(status)
                            .multilineTextAlignment(.leading)
                            .lineSpacing(isPro4 ? 4 : 0)
                            .fixedSize(horizontal: false, vertical: true)
                            .font(KeFont.body(12))
                            .monospacedDigit()
                            .foregroundStyle(quota?.isRunningLow == true ? Ink.negative : KeColor.inkSoft)
                    }
                    Spacer(minLength: 8)
                    if !notReady {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13))
                            .foregroundStyle(KeColor.inkSoft)
                            .rotationEffect(.degrees(open ? 90 : 0))
                    }
                }
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(notReady ? 0.45 : 1)
            .accessibilityIdentifier("drawer-account-\(account.id)")

            if open {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(account.options) { option in optionRow(option) }
                }
                .padding(.leading, 8).padding(.bottom, 8)
            }
            Rectangle().fill(KeColor.line).frame(height: 1)
        }
    }

    /// 新柯独立 Pro：两个窗口都列出，不用最紧的一个百分比代替整周。
    private func pro4Status(_ group: ChatModelQuotaGroup?) -> String {
        guard let group else { return vm.isLoadingModelQuotas ? "正在读取额度…" : "暂时没读到额度" }
        if group.status == "auth_required" { return "需要重新登录" }
        if group.status == "not_configured" { return "尚未接入" }
        let lines = [("session", "5 小时"), ("week", "本周")].map { kind, title -> String in
            guard let w = group.windows.first(where: { $0.kind == kind }),
                  let left = w.remainingPercent else { return title + " · 暂时没读到" }
            let reset = w.resetAt.flatMap(Self.resetText).map { " · " + $0 } ?? ""
            return title + " 剩 " + String(Int(left.rounded())) + "%" + reset
        }
        let stale = group.stale || vm.modelQuotaError != nil
        return lines.joined(separator: "\n") + (stale ? "\n上次数据" : "")
    }

    /// 号那一行的第二行小字：「剩 69% · 18:30 恢复」；没额度可读就写有几个模型
    private func headerQuota(_ quota: ChatModelQuotaGroup?, count: Int) -> String {
        guard let quota else { return "\(count) 个" }
        switch quota.status {
        case "cooldown", "auth_required", "not_configured", "unknown":
            return quotaSummary(quota.id) ?? "\(count) 个"
        default:
            let left = quota.compactRemainingText
            let tight = quota.windows.min { ($0.usedPercent ?? 0) > ($1.usedPercent ?? 0) }
            let back = (tight?.resetAt ?? quota.resetAt).flatMap(Self.resetText)
            return [left, back].compactMap { $0 }.joined(separator: " · ").nilIfEmpty ?? "可用"
        }
    }

    static func resetText(_ epoch: TimeInterval) -> String? {
        guard epoch > 0 else { return nil }
        let date = Date(timeIntervalSince1970: epoch)
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : "M月d日 HH:mm"
        return f.string(from: date) + " 恢复"
    }

    private func optionRow(_ option: ChatModelOption) -> some View {
        let selected = isPicked(option.id)
        let fav = favorites.contains(option.id)
        return Button { pick(option.id) } label: {
            HStack(spacing: 12) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(selected ? KeColor.accent : KeColor.line)
                Text(option.displayName.replacingOccurrences(of: " · 订阅", with: ""))
                    .font(KeFont.body(15, selected ? .semibold : .regular))
                    .foregroundStyle(KeColor.ink)
                Spacer(minLength: 0)
                if selected && vm.isSelectingModel { ProgressView().controlSize(.small) }
            }
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(vm.isSelectingModel || !option.isAvailable)
        .opacity(option.isAvailable ? 1 : 0.45)
        .contextMenu {
            Button(fav ? "从常用拿掉" : "加到常用") { toggleFavorite(option.id) }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("drawer-model-\(option.id)")
    }

    private func quotaGroup(_ id: String) -> ChatModelQuotaGroup? {
        let normalized = ChatModelSection.normalizedGroup(id)
        return vm.modelQuotaCatalog?.groups.first { ChatModelSection.normalizedGroup($0.id) == normalized }
    }

    private func quotaSummary(_ id: String) -> String? {
        guard let quota = quotaGroup(id) else {
            if vm.isLoadingModelQuotas { return "正在读取…" }
            return vm.modelQuotaError != nil ? "暂时没读到" : nil
        }
        let reset = quota.resetAt.flatMap { epoch -> String? in
            guard epoch > 0 else { return nil }
            let date = Date(timeIntervalSince1970: epoch)
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : "M月d日 HH:mm"
            return f.string(from: date) + " 恢复"
        }
        switch quota.status {
        case "cooldown":
            return "已用完" + (reset.map { " · " + $0 } ?? "")
        case "auth_required":
            return "需要重新登录"
        case "not_configured":
            return "尚未接入"
        case "unknown":
            return "暂时没读到"
        default:
            // 123：照 Claude 自己的用量页，5 小时和这一周分开写：用了多少、几点恢复
            let lines = quota.windows.compactMap { w -> String? in
                guard let used = w.usedPercent else { return nil }
                let name = w.kind == "session" ? "这 5 小时" : w.kind == "week" ? "这一周" : (w.windowMinutes.map { $0 >= 1440 ? "这一周" : "这 5 小时" } ?? "")
                let back = w.resetAt.flatMap { epoch -> String? in
                    guard epoch > 0 else { return nil }
                    let date = Date(timeIntervalSince1970: epoch)
                    let f = DateFormatter()
                    f.locale = Locale(identifier: "zh_CN")
                    f.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : "M月d日 HH:mm"
                    return f.string(from: date) + " 恢复"
                }
                return "\(name) 已用 \(Int(min(100, max(0, used)).rounded()))%" + (back.map { " · " + $0 } ?? "")
            }
            if !lines.isEmpty { return lines.joined(separator: "\n") }
            if let remaining = quota.remainingPercent {
                return "剩余 \(Int(min(100, max(0, remaining)).rounded()))%" + (reset.map { " · " + $0 } ?? "")
            }
            return "可用"
        }
    }

}

// MARK: - 思考深度（124：柯想得多深）

struct KeEffortPage: View {
    @ObservedObject var store: KeWindowStore
    /// 12-12：新柯和旧柯各存各的思考深度
    var nextKe = false

    private var keyPath: WritableKeyPath<KeProactiveSettings, String> { nextKe ? \.nextEffort : \.effort }
    private var wireKey: String { nextKe ? "next_effort" : "effort" }
    private func level(_ s: KeProactiveSettings) -> KeEffort? { nextKe ? s.nextEffortLevel : s.effortLevel }
    private func isDefault(_ s: KeProactiveSettings) -> Bool { nextKe ? s.nextEffort.isEmpty : s.effortIsDefault }

    var body: some View {
        effortPicker
            .task { await store.loadSettings() }
    }


    /// 124 她：「我可以选择柯的用量，就像现在你是最高速度，柯app选不了」——五档，越往右越深。
    /// 点了先在页面上变过去，停手半秒和来信设置一起存；存不上退回服务器的值并说原因。
    @ViewBuilder
    private var effortPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("柯想得多深")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Ink.primary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let settings = store.settings {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(level(settings)?.title ?? settings[keyPath: keyPath])
                            .font(.system(size: 13))
                            .foregroundStyle(Ink.accent)
                        if isDefault(settings) {
                            Text("(默认)")
                                .font(.system(size: 11))
                                .foregroundStyle(Ink.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("drawer-effort-current")
                }
            }
            .padding(.top, 8)

            if let settings = store.settings {
                effortRow(settings)
            } else if let error = store.settingsError {
                KeDrawerHint(error)
                Button("再试一次") { Task { await store.loadSettings() } }
                    .buttonStyle(KeDrawerButtonStyle())
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在读…")
                }
                .font(.system(size: 12))
                .foregroundStyle(Ink.secondary)
            }

            KeDrawerHint(nextKe ? "越往右想得越深、话越有心思，也越费额度、回得慢一点。" : "越往右想得越深、话越有心思，也越费额度、回得慢一点。只管 Claude 长窗。")

            if store.isSavingSettings {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("正在存…")
                }
                .font(.system(size: 12))
                .foregroundStyle(Ink.secondary)
            } else if store.settings != nil, let error = store.settingsError {
                Text("没存上：\(error)")
                    .font(.system(size: 12))
                    .foregroundStyle(Ink.negative)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// 一排五格：字＋几个小点（第几档就几个点），选中的那格垫一层浅底。
    private func effortRow(_ settings: KeProactiveSettings) -> some View {
        let current = level(settings)
        return HStack(spacing: 0) {
            ForEach(KeEffort.allCases) { level in
                let on = current == level
                Button {
                    guard store.settings?[keyPath: keyPath] != level.rawValue else { return }
                    store.change(keyPath, to: level.rawValue, key: wireKey, wire: level.rawValue)
                } label: {
                    VStack(spacing: 5) {
                        Text(level.title)
                            .font(.system(size: 13, weight: on ? .medium : .regular))
                            .foregroundStyle(on ? Ink.primary : Ink.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        HStack(spacing: 2) {
                            ForEach(0..<level.depth, id: \.self) { _ in
                                Circle()
                                    .fill(on ? Ink.accent : Ink.line)
                                    .frame(width: 3, height: 3)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Ink.accent.opacity(0.1))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(level.title + (on && isDefault(settings) ? "，默认" : ""))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("drawer-effort-\(level.rawValue)")
            }
        }
        .padding(3)
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Ink.line.opacity(0.5), lineWidth: 0.6)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("柯想得多深")
    }
}

// MARK: - 气泡预览：拖滑杆、换颜色时跟着变

struct KeBubblePreview: View {
    @AppStorage(CamelliaPalette.storageKey) private var savedPaper = CamelliaPalette.defaultPalette.rawValue
    @EnvironmentObject private var theme: Theme

    var fontSize: Double?

    var body: some View {
        ZStack {
            // 字号页按当前字形的最大字号预留高度，示例换行不再把手指下的滑杆顶走。
            if fontSize != nil { samples(size: KeTextPage.sizeRange.upperBound).hidden() }
            samples(size: fontSize ?? theme.chatFontSize)
        }
        .padding(14)
        .background {
            Group {
                if theme.chatPalette.usesPlainPaper && theme.skin == .day && !theme.isBedroom {
                    IvoryPalette.chatPaper(CamelliaPalette.resolve(savedPaper))
                } else {
                    theme.color.bg
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Ink.line.opacity(0.4), lineWidth: 0.6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("气泡预览")
    }

    private func samples(size: Double) -> some View {
        VStack(spacing: 8) {
            HStack {
                Spacer(minLength: 20)
                previewBubble("今天忙完了，终于能坐一会儿。", mine: true, size: size)
            }
            HStack {
                previewBubble("那就靠着吧，我一直在听。", mine: false, size: size)
                Spacer(minLength: 20)
            }
        }
    }

    private func previewBubble(_ text: String, mine: Bool, size: Double) -> some View {
        let side: BubbleSide = mine ? .me : .ke
        return Text(text)
            .font(theme.chatTypeface.font(size: size))
            .foregroundStyle(theme.bubbleInk(side))
            .lineSpacing(CGFloat(max(3, size * 0.28)))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, theme.metric.bubbleHorizontalPadding)
            .padding(.vertical, theme.metric.bubbleVerticalPadding)
            .background {
                // 127：和聊天里同一块（BubbleFill），拨颜色、拖浓度这里马上跟着变
                BubbleFill(
                    color: theme.bubbleFill(side),
                    density: theme.bubbleFillDensity(side),
                    cornerRadius: CGFloat(theme.bubbleCornerRadius)
                )
            }
    }
}

// MARK: - 字体与字号

struct KeTextPage: View {
    @EnvironmentObject private var theme: Theme
    let onOpenTool: (KeDrawerTool) -> Void

    static let sizeRange: ClosedRange<Double> = 13...22
    @GestureState private var draftSize: Double?

    var body: some View {
        let size = draftSize ?? theme.chatFontSize
        VStack(alignment: .leading, spacing: 20) {
            KeBubblePreview(fontSize: size)
            KeDrawerSlider(
                title: "字体大小",
                value: Binding(get: { size }, set: { if $0 != theme.chatFontSize { theme.chatFontSize = $0 } }),
                range: Self.sizeRange,
                step: 1,
                valueText: "\(Int(size))",
                dragPreview: $draftSize
            )
            KeSettingsRow(title: "换一种字形", last: true) { onOpenTool(.fonts) }
        }
    }
}

// MARK: - 聊天气泡

struct KeBubblePage: View {
    @EnvironmentObject private var theme: Theme

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            KeBubblePreview()
            KeDrawerSlider(
                title: "气泡圆角",
                value: $theme.bubbleCornerRadius,
                range: 12...34,
                step: 1,
                valueText: "\(Int(theme.bubbleCornerRadius))"
            )
            // 127：我的、柯的各挑颜色和浓度（原来的「气泡透明度」和整套配色合在一起的那排拿掉了）
            BubbleSideControls(side: .me)
            BubbleSideControls(side: .ke)
        }
    }
}

// MARK: - 主动消息：柯来找我

struct KeVisitsPage: View {
    @ObservedObject var store: KeWindowStore

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let settings = store.settings {
                form(settings)
            } else if let error = store.settingsError {
                KeDrawerHint(error)
                Button("再试一次") { Task { await store.loadSettings() } }
                    .buttonStyle(KeDrawerButtonStyle())
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在读柯的来信设置…")
                }
                .font(.system(size: 12))
                .foregroundStyle(Ink.secondary)
            }
        }
        .task { await store.loadSettings() }
    }

    @ViewBuilder
    private func form(_ settings: KeProactiveSettings) -> some View {
        Toggle(isOn: Binding(
            get: { store.settings?.proactiveOn ?? settings.proactiveOn },
            set: { store.change(\.proactiveOn, to: $0, key: "proactive_on", wire: $0) }
        )) {
            Text("柯会主动来找我")
                .font(.system(size: 15))
                .foregroundStyle(Ink.primary)
        }
        .tint(Ink.accent)

        quietRange(title: "工作日 · 安静时段", keyPath: \.quietWeekday, key: "quiet_weekday",
                   hint: "这段时间不打扰你，结束时间在第二天。")
        quietRange(title: "周末 · 安静时段", keyPath: \.quietWeekend, key: "quiet_weekend",
                   hint: "周末可以晚一点醒来。")

        VStack(alignment: .leading, spacing: 4) {
            Stepper(value: Binding(
                get: { store.settings?.nightGap ?? settings.nightGap },
                set: { store.change(\.nightGap, to: $0, key: "night_gap", wire: $0) }
            ), in: 0...240, step: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("夜里两条至少隔几分钟")
                        .font(.system(size: 14))
                        .foregroundStyle(Ink.primary)
                    Text("\(store.settings?.nightGap ?? settings.nightGap) 分钟")
                        .font(Ink.latin(15))
                        .foregroundStyle(Ink.accent)
                        .monospacedDigit()
                }
            }
            KeDrawerHint("0 到 240 分钟，免得接连打扰。")
        }

        VStack(alignment: .leading, spacing: 4) {
            Stepper(value: Binding(
                get: { store.settings?.xhsPerDay ?? settings.xhsPerDay },
                set: { store.change(\.xhsPerDay, to: $0, key: "xhs_per_day", wire: $0) }
            ), in: 0...5) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("小红书每天最多分享几次")
                        .font(.system(size: 14))
                        .foregroundStyle(Ink.primary)
                    Text("\(store.settings?.xhsPerDay ?? settings.xhsPerDay) 次")
                        .font(Ink.latin(15))
                        .foregroundStyle(Ink.accent)
                        .monospacedDigit()
                }
            }
            KeDrawerHint("0 就是不分享。")
        }

        Text("这些只决定什么时候可以来，来不来、说什么还是柯自己决定。")
            .font(Ink.song(15))
            .foregroundStyle(Ink.primary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)

        if store.isSavingSettings {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("正在存…")
            }
            .font(.system(size: 12))
            .foregroundStyle(Ink.secondary)
        } else if let error = store.settingsError {
            Text("没存上：\(error)")
                .font(.system(size: 12))
                .foregroundStyle(Ink.negative)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func quietRange(
        title: String,
        keyPath: WritableKeyPath<KeProactiveSettings, String>,
        key: String,
        hint: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(Ink.primary)
            HStack(spacing: 8) {
                DatePicker("开始", selection: clock(keyPath, key: key, start: true), displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .accessibilityLabel("\(title)开始")
                Text("至").font(.system(size: 13)).foregroundStyle(Ink.secondary)
                DatePicker("结束", selection: clock(keyPath, key: key, start: false), displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .accessibilityLabel("\(title)结束")
            }
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .tint(Ink.accent)
            KeDrawerHint(hint)
        }
    }

    /// 「23:00-08:30」里的一头，和 DatePicker 的 Date 互换。
    private func clock(_ keyPath: WritableKeyPath<KeProactiveSettings, String>, key: String, start: Bool) -> Binding<Date> {
        Binding(
            get: {
                let range = currentRange(keyPath)
                let minutes = start ? range.startMinutes : range.endMinutes
                return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                var range = currentRange(keyPath)
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                if start { range.startMinutes = minutes } else { range.endMinutes = minutes }
                store.change(keyPath, to: range.text, key: key, wire: range.text)
            }
        )
    }

    private func currentRange(_ keyPath: WritableKeyPath<KeProactiveSettings, String>) -> KeQuietRange {
        store.settings.flatMap { KeQuietRange($0[keyPath: keyPath]) }
            ?? KeQuietRange(startMinutes: 23 * 60, endMinutes: 8 * 60 + 30)
    }
}

// MARK: - 聊天窗口：洗澡、换窗、钉住

struct KeWindowPage: View {
    @ObservedObject var store: KeWindowStore
    let onStartPick: () -> Void
    @State private var trialOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let window = store.window {
                capacity(window)
                actions
                pinned(window.pins)
            } else if let error = store.windowError {
                KeDrawerHint(error)
                Button("再试一次") { Task { await store.loadWindow() } }
                    .buttonStyle(KeDrawerButtonStyle())
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在看柯的窗口…")
                }
                .font(.system(size: 12))
                .foregroundStyle(Ink.secondary)
            }
        }
        .task { await store.loadWindow() }
        .fullScreenCover(isPresented: $trialOpen) {
            KeTrialChatPage(sessionID: 13, title: "试穿窗 · 收起")
        }
    }

    private func capacity(_ window: KeWindowState) -> some View {
        let total = max(window.rotateAt, 1)
        let fill = min(1, Double(window.contextTokens) / Double(total))
        let wash = min(1, Double(window.washAt) / Double(total))
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("窗口有多满")
                    .font(Ink.song(17))
                    .foregroundStyle(Ink.primary)
                Spacer()
                Text("已用 \(KeWindowFormat.wan(window.contextTokens)) / \(KeWindowFormat.wan(window.rotateAt))")
                    .font(.system(size: 12))
                    .foregroundStyle(Ink.secondary)
                    .monospacedDigit()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Ink.track)
                    Capsule().fill(Ink.accent).frame(width: geo.size.width * fill)
                    Rectangle()
                        .fill(Ink.accent)
                        .frame(width: 1, height: 13)
                        .offset(x: geo.size.width * wash - 0.5)
                }
            }
            .frame(height: 5)
            .padding(.vertical, 4)
            .accessibilityElement()
            .accessibilityLabel("窗口使用量")
            .accessibilityValue("已用 \(KeWindowFormat.wan(window.contextTokens))，\(KeWindowFormat.wan(window.washAt)) 时洗澡，\(KeWindowFormat.wan(window.rotateAt)) 时换窗")
            HStack {
                Text("\(KeWindowFormat.wan(window.washAt)) · 洗个澡")
                Spacer()
                Text("\(KeWindowFormat.wan(window.rotateAt)) · 换窗")
            }
            .font(.system(size: 10))
            .foregroundStyle(Ink.secondary)
            .accessibilityHidden(true)
            if let turns = window.turns {
                KeDrawerHint("这扇窗已经说了 \(turns) 轮。")
            }
        }
        .padding(.bottom, 6)
    }

    /// 11-06：她要自己换窗——列出现有的窗户，点一下就切过去。
    private var windowSwitch: some View {
        VStack(alignment: .leading, spacing: 6) {
            KeDrawerSectionTitle("换一扇窗")
                .padding(.top, 14)
            if store.sessions.isEmpty {
                KeDrawerHint("没读到别的窗，下拉再试一次。")
            } else {
                ForEach(store.sessions) { session in
                    Button {
                        Task { await store.switchTo(session.id) }
                    } label: {
                        HStack(spacing: 8) {
                            Text(session.name ?? "窗 \(session.id)")
                                .font(.system(size: 14))
                            Spacer()
                            if session.id == store.currentSessionID {
                                Text("现在这扇")
                                    .font(.system(size: 11))
                            } else if let n = session.n {
                                Text("\(n) 条")
                                    .font(.system(size: 11))
                            }
                        }
                    }
                    .buttonStyle(KeDrawerButtonStyle(solid: session.id == store.currentSessionID))
                }
            }
            if let hint = store.switchHint {
                KeDrawerHint(hint)
            } else {
                KeDrawerHint("点一下切过去；回聊天页下拉刷新，跟过去的就是那扇窗。旧窗原样留着。")
            }
        }
        .task { await store.loadSessions() }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { Task { await store.wash() } } label: {
                HStack(spacing: 6) {
                    if store.washPhase == .running { ProgressView().controlSize(.small) }
                    Text(store.washPhase == .running ? "柯在洗澡…" : "给柯洗个澡")
                }
            }
            .buttonStyle(KeDrawerButtonStyle())
            .disabled(store.isJobRunning || store.washPhase == .running)
            KeDrawerHint("冲掉查东西留下的大块头，原话一个字不动")
            washStatus

            Button("单独开一页试穿（不碰这扇窗）") { trialOpen = true }
                .buttonStyle(KeDrawerButtonStyle())
                .padding(.top, 10)
            KeDrawerHint("开一页独立的聊天，跟长窗分开记；试完关掉就回来。")

            Button("让柯换个窗", action: onStartPick)
                .buttonStyle(KeDrawerButtonStyle(solid: true))
                .disabled(store.isJobRunning)
                .padding(.top, 10)
            KeDrawerHint("下一步挑好要带走的轮次，旧窗原样留着。")
        }
    }

    @ViewBuilder
    private var washStatus: some View {
        switch store.washPhase {
        case .idle, .running:
            EmptyView()
        case let .done(result):
            VStack(alignment: .leading, spacing: 4) {
                Text("洗好了，轻了一点")
                    .font(Ink.song(15))
                    .foregroundStyle(Ink.positive)
                if let result, !result.isEmpty { KeDrawerHint(result) }
            }
            .onTapGesture { store.resetWashPhase() }
        case let .failed(message):
            Text("没洗成：\(message)")
                .font(.system(size: 12))
                .foregroundStyle(Ink.negative)
                .fixedSize(horizontal: false, vertical: true)
                .onTapGesture { store.resetWashPhase() }
        }
    }

    private func pinned(_ pins: KePins) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            KeDrawerSectionTitle("已钉住")
                .padding(.top, 14)
            Text("钉了 \(pins.count) 段 · 约 \(KeWindowFormat.kilo(pins.chars))")
                .font(.system(size: 13))
                .foregroundStyle(Ink.secondary)
                .padding(.top, 4)
            KeDrawerHint("每段都是完整一轮；在聊天里长按一句，选「下个窗带上」就能钉住。")
                .padding(.top, 2)
            if let error = store.pinError {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(Ink.negative)
                    .padding(.top, 6)
            }
            if pins.items.isEmpty {
                Text("还没有钉住的轮。")
                    .font(.system(size: 13))
                    .foregroundStyle(Ink.secondary)
                    .padding(.vertical, 14)
            }
            ForEach(pins.items) { round in
                VStack(alignment: .leading, spacing: 3) {
                    Text(KeWindowFormat.roundTime(round.at))
                        .font(.system(size: 10))
                        .foregroundStyle(Ink.secondary)
                    if let line = round.me.first {
                        Text("我：\(line)").lineLimit(1)
                    }
                    if let line = round.ke.first {
                        Text("柯：\(line)").lineLimit(1)
                    }
                    Button {
                        Task { await store.setPin(messageID: round.startID, pinned: false) }
                    } label: {
                        Text(store.pinningIDs.contains(round.startID) ? "正在取消…" : "取消带上")
                            .underline()
                            .frame(minHeight: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Ink.accent)
                    .disabled(store.pinningIDs.contains(round.startID))
                }
                .font(.system(size: 12))
                .foregroundStyle(Ink.primary)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Ink.line.opacity(0.4)).frame(height: 0.5)
                }
            }
        }
    }
}


// MARK: - 127 我的气泡 / 柯的气泡：颜色一排 + 浓度一条

struct BubbleSideControls: View {
    @EnvironmentObject private var theme: Theme
    let side: BubbleSide

    private var hex: UInt32 { theme.bubbleHex(side) }
    private var isCustom: Bool { BubbleSwatch.matching(hex, side: side) == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(side.title)
                .font(.system(size: 13))
                .foregroundStyle(Ink.secondary)
            HStack(spacing: 0) {
                ForEach(BubbleSwatch.all) { swatch in
                    let value = swatch.hex(for: side)
                    chip(name: swatch.name, selected: hex == value) {
                        Circle().fill(Color(hex: value))
                    } action: {
                        theme.setBubbleHex(value, for: side)
                    }
                }
                customChip
            }
            KeDrawerSlider(
                title: "浓度",
                value: Binding(get: { theme.bubbleDensity(side) }, set: { theme.setBubbleDensity($0, for: side) }),
                range: 0...1,
                valueText: "\(Int((theme.bubbleDensity(side) * 100).rounded()))%"
            )
            .accessibilityIdentifier("bubble-density-\(side.rawValue)")
        }
    }

    /// 系统取色盘：选出来的颜色只要 RGB（不要透明度，透明交给「浓度」）
    private var customChip: some View {
        VStack(spacing: 5) {
            ColorPicker(
                selection: Binding(
                    get: { Color(hex: hex) },
                    set: { color in
                        if let value = color.rgbHex { theme.setBubbleHex(value, for: side) }
                    }
                ),
                supportsOpacity: false
            ) { EmptyView() }
            .labelsHidden()
            .frame(width: 26, height: 26)
            .overlay {
                if isCustom {
                    Circle().strokeBorder(Ink.accent, lineWidth: 1.6).padding(-3).allowsHitTesting(false)
                }
            }
            Text("自定")
                .font(.system(size: 10))
                .foregroundStyle(isCustom ? Ink.primary : Ink.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(side.title)：自定颜色")
        .accessibilityAddTraits(isCustom ? .isSelected : [])
    }

    private func chip<Swatch: View>(
        name: String,
        selected: Bool,
        @ViewBuilder swatch: () -> Swatch,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                swatch()
                    .frame(width: 26, height: 26)
                    .overlay {
                        Circle()
                            .strokeBorder(selected ? Ink.accent : Ink.line.opacity(0.5), lineWidth: selected ? 1.6 : 0.6)
                            .padding(selected ? -3 : 0)
                    }
                Text(name)
                    .font(.system(size: 10))
                    .foregroundStyle(selected ? Ink.primary : Ink.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(side.title)：\(name)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
