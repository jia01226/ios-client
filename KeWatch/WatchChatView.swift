import SwiftUI

/// 手表上的聊天：她在右、柯在左，最底下一颗「说话」。点了是系统的输入（语音、手写、表情）。
struct WatchChatView: View {
    @EnvironmentObject private var link: WatchLink
    @Environment(\.scenePhase) private var scenePhase
    @State private var messages: [WatchMessage] = []
    @State private var draft = ""
    @State private var waiting = false        // 柯在回
    @State private var note: String?          // 连不上、没登录这类给她看的一句
    @State private var poll: Task<Void, Never>?
    @StateObject private var voice = WatchVoice()
    @State private var hearing = false        // 录完了，在等服务器认字

    var body: some View {
        NavigationStack {
            Group {
                if !link.paired {
                    notPaired
                } else {
                    chat
                }
            }
            .navigationTitle("柯")
            // 11-25：手表上下拉刷新不灵（ScrollView 的 refreshable 在手表上不起作用），给一颗看得见的按钮
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await refresh() } } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新")
                }
            }
        }
        // 11-25 她：「我在手机回复了柯，但是手表没有显示」——原来只在打开那一下拉一次。
        // 现在：抬腕回到前台马上拉；开着的时候每 6 秒看一眼（她在手机上聊，手表跟着走）
        .task(id: TaskKey(base: link.baseURL, active: scenePhase == .active)) {
            guard scenePhase == .active else { return }
            await refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(6))
                if Task.isCancelled { break }
                if poll == nil || poll?.isCancelled == true || !waiting { await refresh(quiet: true) }
            }
        }
    }

    private struct TaskKey: Equatable {
        let base: URL?
        let active: Bool
    }

    private var notPaired: some View {
        VStack(spacing: 8) {
            Text("在手机上打开一次柯")
                .font(.headline)
            Text("手机会把登录递过来，手表就能聊了")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("再试一次") { link.askPhone() }
        }
        .padding()
    }

    private var chat: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(messages) { bubble($0).id($0.id) }
                    if waiting {
                        HStack {
                            Text("柯在打字…").font(.footnote).foregroundStyle(.secondary)
                            Spacer()
                        }
                        .id(-1)
                    }
                    if let note {
                        Text(note).font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center)
                    }
                    // 12-23：点一下开始录、再点一下发（录音交给腾讯云认字）；旁边的键盘还是系统输入
                    HStack(spacing: 6) {
                        Button {
                            Task { await toggleRecording() }
                        } label: {
                            Label(voice.isRecording ? "说完了" : (hearing ? "在听…" : "说话"),
                                  systemImage: voice.isRecording ? "stop.fill" : "mic.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .tint(voice.isRecording ? .red : nil)
                        .disabled(hearing)
                        TextFieldLink(prompt: Text("跟柯说…")) {
                            Image(systemName: "keyboard")
                        } onSubmit: { text in
                            Task { await send(text) }
                        }
                        .frame(width: 44)
                    }
                    .padding(.top, 4)
                    .id(-2)
                }
            }
            .onChange(of: messages) { _, _ in
                withAnimation { proxy.scrollTo(-2, anchor: .bottom) }
            }
            .onAppear { proxy.scrollTo(-2, anchor: .bottom) }
        }
    }

    private func bubble(_ m: WatchMessage) -> some View {
        HStack {
            if m.fromHer { Spacer(minLength: 18) }
            HStack(alignment: .top, spacing: 4) {
                // 12-23：柯的话点一下用他的嗓子念
                if !m.fromHer, voice.playingID == m.id || voice.loadingID == m.id {
                    Image(systemName: voice.playingID == m.id ? "speaker.wave.2.fill" : "ellipsis")
                        .font(.system(size: 11))
                        .symbolEffect(.variableColor.iterative, isActive: voice.playingID == m.id)
                }
                Text(m.text)
                    .font(.system(size: 15))
            }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(m.fromHer ? Color(red: 0.62, green: 0.20, blue: 0.27) : Color.white.opacity(0.14))
                )
            if !m.fromHer { Spacer(minLength: 18) }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard !m.fromHer, let api else { return }
            voice.toggle(m, api: api)
        }
    }

    private func toggleRecording() async {
        if voice.isRecording {
            guard let audio = voice.stopRecording(), let api else { return }
            hearing = true
            defer { hearing = false }
            do {
                let text = try await api.recognize(audio)
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    note = "没听清，再说一次"
                } else {
                    await send(text)
                }
            } catch WatchAPIError.unauthorized {
                note = "登录过期了，在手机上打开一次柯"
                link.askPhone()
            } catch {
                note = "这会儿听不了，再试试"
            }
        } else if !(await voice.startRecording()) {
            note = "要在手表的设置里让柯用麦克风"
        }
    }

    private var api: WatchAPI? { link.baseURL.map { WatchAPI(baseURL: $0) } }

    private func refresh(quiet: Bool = false) async {
        guard let api else { return }
        do {
            let fresh = try await api.recent()
            // 她刚说的那句还没落库时（本地先摆上去的那条），别被拉回来的旧列表盖掉
            if waiting, let pending = messages.last, pending.id >= Int.max - 1000,
               !fresh.contains(where: { $0.fromHer && $0.text == pending.text }) {
                messages = fresh + [pending]
            } else if fresh != messages {
                messages = fresh
            }
            note = nil
        } catch WatchAPIError.unauthorized {
            note = "登录过期了，在手机上打开一次柯"
            link.askPhone()
        } catch {
            if !quiet { note = "这会儿连不上，下拉再试试" }
        }
    }

    private func send(_ raw: String) async {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let api else { return }
        let lastID = messages.last?.id ?? 0
        // 先把她这句摆上去，不让她觉得没发出去
        messages.append(WatchMessage(id: Int.max - messages.count, fromHer: true, text: text, createdAt: ""))
        waiting = true
        note = nil
        do {
            try await api.send(text)
        } catch {
            waiting = false
            note = "刚才那句没发出去，再说一次吧"
            messages.removeAll { $0.id >= Int.max - 1000 }
            return
        }
        // 柯想好要几秒到一两分钟：每 3 秒看一眼，等到他在我这句之后的回话
        poll?.cancel()
        poll = Task {
            for _ in 0..<60 {
                try? await Task.sleep(for: .seconds(3))
                if Task.isCancelled { return }
                guard let fresh = try? await api.recent() else { continue }
                messages = fresh
                let mine = fresh.last(where: { $0.fromHer && $0.id > lastID })?.id ?? lastID
                if fresh.contains(where: { !$0.fromHer && $0.id > mine }) {
                    // 他可能分几条说，再等一小会儿收齐
                    try? await Task.sleep(for: .seconds(4))
                    if let more = try? await api.recent() { messages = more }
                    break
                }
            }
            waiting = false
        }
    }
}
