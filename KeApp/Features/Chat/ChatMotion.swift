import SwiftUI

enum ChatMotion {
    static func spring(_ reduced: Bool) -> Animation {
        reduced ? .easeOut(duration: 0.1) : .spring(response: 0.32, dampingFraction: 0.82)
    }
    static func pop(_ reduced: Bool, from origin: UnitPoint = .bottomLeading) -> AnyTransition {
        reduced ? .opacity : .scale(scale: 0.78, anchor: origin).combined(with: .opacity)
    }
    /// 与原详情相同，只显示可见的内容；不读取英文底稿或工具过程。
    static func note(_ message: Message) -> String? {
        let parts = [message.thoughtSummary, message.thoughtNote].compactMap {
            $0?.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }
}

struct FoldedThought: View {
    let text: String
    let details: () -> Void
    @EnvironmentObject private var theme: Theme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var shown = false

    var body: some View {
        Button(action: details) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("小心思", systemImage: "heart")
                    Spacer()
                    Text("详情").font(KeFont.body(12))
                    Image(systemName: "chevron.right")
                }
                .font(KeFont.body(12, .medium)).foregroundStyle(theme.chatAccent)
                Text(text).font(theme.font.thinkingBody).foregroundStyle(theme.chatTextPrimary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(4).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.48)))
            .scaleEffect(shown || reduced ? 1 : 0.78, anchor: .topLeading)
            .opacity(shown ? 1 : 0)
            .onAppear { withAnimation(ChatMotion.spring(reduced)) { shown = true } }
        }
        .buttonStyle(.plain)
        .padding(.leading, theme.metric.thinkingHorizontalPadding)
        .padding(.trailing, 40).padding(.vertical, 8)
        .accessibilityIdentifier("inline-thought")
    }
}

/// 原始文本及 UTF-16 选区组成一个快照，防止切换草稿或在动画期间继续打字后覆盖新内容。
struct ChatDraftEdit: Equatable {
    let text: String
    let target: NSRange
    struct Undo: Equatable {
        let before: String
        let after: String
    }
    static let titles = ["润色", "简短", "撒娇"]
    init(_ text: String, selection: NSRange? = nil) {
        self.text = text
        target = selection ?? NSRange(text.startIndex..<text.endIndex, in: text)
    }
    func applying(_ style: Int, to current: String) -> Undo? {
        guard current == text, let r = Range(target, in: current), !r.isEmpty else { return nil }
        let original = String(current[r])
        let clipped = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clipped.isEmpty, !clipped.contains("://"), !clipped.contains("\n") else { return nil }
        let whole = r.upperBound == current.endIndex
        let stop = "。！!？?，,～~…"
        let mark = clipped.last.map { stop.contains($0) } == true ? String(clipped.suffix(1)) : ""
        let body = String(clipped.dropLast(mark.count))
        let result: String
        switch style {
        case 0:
            let polished = body.replacingOccurrences(of: "特别特别", with: "格外")
                .replacingOccurrences(of: "就是想", with: "想")
                .replacingOccurrences(of: "我想问一下", with: "想问问你")
                .replacingOccurrences(of: ",", with: "，")
            result = polished + (whole && mark.isEmpty ? "。" : mark)
        case 1:
            let compact = body.replacingOccurrences(of: "特别特别", with: "好")
                .replacingOccurrences(of: "那个，", with: "")
                .replacingOccurrences(of: "其实我", with: "我")
                .replacingOccurrences(of: "真的好", with: "好")
            result = compact + mark
        case 2:
            if ["我今天真的特别特别想你", "今天好想你", "我今天好想你"].contains(body) {
                result = "今天好想好想你，快来抱抱我" + (whole ? "嘛。" : "嘛")
            } else {
                let question = mark == "?" || mark == "？" || body.hasSuffix("吗")
                let ending = question || body.hasSuffix("嘛") || body.hasSuffix("呀") ? "" : "呀"
                result = body + ending + (whole && !question ? "～" : mark)
            }
        default: return nil
        }
        guard !body.isEmpty, !result.isEmpty else { return nil }
        let replacement = original.replacingOccurrences(of: clipped, with: result)
        let changed = current.replacingCharacters(in: r, with: replacement)
        guard changed != text else { return nil }
        return .init(before: current, after: changed)
    }
}

@available(iOS 18.0, *)
struct SelectionComposer: View {
    @Binding var draft: String
    @State private var selection: TextSelection?
    @EnvironmentObject private var theme: Theme
    let onSelect: (ChatDraftEdit?) -> Void

    var body: some View {
        TextField("和柯说点什么…", text: $draft, selection: $selection,
                  prompt: Text("和柯说点什么…").foregroundColor(theme.chatTextSecondary), axis: .vertical)
            .onChange(of: selection) { _, value in
                if let value, case .selection(let r) = value.indices, !r.isEmpty,
                   r.lowerBound >= draft.startIndex, r.upperBound <= draft.endIndex {
                    onSelect(ChatDraftEdit(draft, selection: NSRange(r, in: draft)))
                } else {
                    onSelect(nil)
                }
            }
    }
}

struct DraftChoiceBar: View {
    @Binding var choice: Int
    let apply: (Int) -> Void
    let close: () -> Void
    @Namespace private var slider
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "wand.and.stars").padding(.leading, 12)
            ForEach(ChatDraftEdit.titles.indices, id: \.self) { i in
                Button { apply(i) } label: {
                    Text(ChatDraftEdit.titles[i]).font(KeFont.body(14, .medium))
                        .frame(minWidth: 56, minHeight: 40)
                        .background {
                            if i == choice {
                                Capsule().fill(KeColor.accent.opacity(0.34))
                                    .matchedGeometryEffect(id: "choice", in: slider)
                            }
                        }.contentShape(Capsule())
                }.accessibilityIdentifier("motion-edit-\(i)")
            }
            Button(action: close) {
                Image(systemName: "xmark").font(.footnote).frame(width: 40, height: 40)
            }.accessibilityLabel("收起润色")
        }
        .buttonStyle(.plain).foregroundStyle(KeColor.buttonText)
        .padding(4).background(KeColor.paper.opacity(0.87), in: Capsule())
        .background(.thinMaterial, in: Capsule())
        .shadow(color: KeColor.accentText.opacity(0.14), radius: 12, y: 4)
        .animation(ChatMotion.spring(reduced), value: choice)
    }
}

struct QuickModelPanel: View {
    @ObservedObject var vm: ChatViewModel
    @ObservedObject var store: KeWindowStore
    let dismiss: () -> Void
    let allModels: () -> Void
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var busy = false
    private var page: KeModelPage { KeModelPage(vm: vm, store: store) }
    private var rows: [ChatModelOption] {
        let accounts = page.accounts
        let options = accounts.flatMap(\.options)
        let visible = options.first { page.isPicked($0.id) }
        var result: [ChatModelOption] = []
        for key in ["claude_1", "gpt_1", "deepseek"] {
            let group = accounts.first { $0.id == key }?.options ?? []
            if let pick = group.first(where: { page.isPicked($0.id) }) ?? group.first(where: \.isAvailable) {
                result.append(pick)
            }
        }
        if let visible, !result.contains(where: { $0.id == visible.id }) { result.insert(visible, at: 0) }
        return result
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(vm.selectedModel == "next-ke" ? "新柯 · 切换模型" : "切换模型")
                Spacer()
                if busy || vm.isLoadingModels { ProgressView().controlSize(.small) }
                else { Image(systemName: "sparkles") }
            }.font(KeFont.body(13, .medium)).foregroundStyle(KeColor.accentText).padding(12)
            ForEach(rows) { option in
                let selected = page.isPicked(option.id)
                Button {
                    Task { await select(option) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: symbol(option)).foregroundStyle(KeColor.accentText)
                        Text(modelName(option))
                            .font(KeFont.body(15, selected ? .semibold : .regular))
                            .lineLimit(2).minimumScaleFactor(0.85)
                        Spacer(minLength: 0)
                        if selected { Image(systemName: "checkmark") }
                    }
                    .padding(.horizontal, 12).frame(minHeight: 48).contentShape(Rectangle())
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 16).fill(KeColor.accent.opacity(0.24))
                                .matchedGeometryEffect(id: "selection", in: highlight)
                        }
                    }
                }
                .disabled(!option.isAvailable || busy || vm.isSelectingModel || (vm.selectedModel == "next-ke" && store.settings == nil))
                .accessibilityIdentifier("motion-model-\(option.id)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            if let error = vm.modelError ?? store.settingsError {
                Text(error).font(KeFont.body(12)).foregroundStyle(KeColor.accentText).padding(.horizontal, 12)
            }
            Button(action: allModels) {
                HStack {
                    Text("全部模型与额度")
                    Spacer()
                    Image(systemName: "chevron.right")
                }.font(KeFont.body(14)).padding(12).contentShape(Rectangle())
            }.accessibilityIdentifier("motion-all-models")
        }
        .buttonStyle(.plain).foregroundStyle(KeColor.ink)
        .padding(8).frame(width: 280)
        .background(KeColor.paper.opacity(0.9), in: RoundedRectangle(cornerRadius: 28))
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 28))
        .shadow(color: KeColor.accentText.opacity(0.16), radius: 20, y: 8)
        .animation(ChatMotion.spring(reduced), value: rows.first(where: { page.isPicked($0.id) })?.id)
        .task {
            if store.settings == nil { await store.loadSettings() }
            await vm.loadModels()
#if DEBUG
            if KeMotionLab.reel {
                try? await Task.sleep(for: .milliseconds(1280))
                if !Task.isCancelled, let alternative = rows.first(where: { $0.id.contains("codex") && $0.isAvailable }) {
                    await select(alternative)
                }
            }
#endif
        }
    }
    private func modelName(_ option: ChatModelOption) -> String {
        let name = option.displayName.replacingOccurrences(of: " · 订阅", with: "")
        if option.id.contains("deepseek") && !name.lowercased().contains("deepseek") { return "DeepSeek " + name }
        if option.id.contains("claude") && !name.lowercased().contains("claude") { return "Claude " + name }
        return name
    }
    private func symbol(_ option: ChatModelOption) -> String {
        if option.id.contains("claude") { return "sun.max" }
        if option.id.contains("deepseek") { return "water.waves" }
        return "sparkles"
    }
    @MainActor private func select(_ option: ChatModelOption) async {
        guard !busy, !vm.isSelectingModel else { return }
        busy = true
        defer { busy = false }
        if vm.selectedModel == "next-ke" {
            page.pick(option.id)
            try? await Task.sleep(for: .milliseconds(520))
            while store.isSavingSettings && !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
            }
        } else {
            await vm.selectModel(option.id)
            try? await Task.sleep(for: .milliseconds(330))
        }
        if !Task.isCancelled && page.isPicked(option.id) && vm.modelError == nil && store.settingsError == nil {
            dismiss()
        }
    }
}
