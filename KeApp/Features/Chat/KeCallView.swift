import AVFoundation
import SwiftUI

// MARK: - 12-22 电话第一版：一来一回
// 她按住说话 → iPhone 自己听成字 → 照常当一条消息发给柯（记录、记忆都跟聊天一样）
// → 等柯回完 → 念给她听。嗓子先问服务器（/api/voice/tts，配了 key 才有），
// 没有就用 iPhone 自带的中文声音。
// 坑都照 Cheiineeey/callhome 的 docs/SINCE_THE_PWA.md 避：回声消除要在取输入格式之前开、
// 括号里的动作和暗号不念、柯这轮没文字（只发了表情/卡片）不能干等。

@MainActor
final class KeCallEngine: NSObject, ObservableObject {
    enum Phase: Equatable {
        case idle, listening, waiting, speaking
        case problem(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var heard = ""
    @Published private(set) var keLine = ""
    @Published private(set) var startedAt = Date()

    private let vm: ChatViewModel
    private let api: APIClient
    private let ears = KeVoiceRecorder()
    private var player: AVAudioPlayer?
    private let synth = AVSpeechSynthesizer()
    private var turn: Task<Void, Never>?

    init(vm: ChatViewModel, api: APIClient) {
        self.vm = vm
        self.api = api
        super.init()
        synth.delegate = self
    }

    // MARK: 接通 / 挂断

    func pickUp() async {
        startedAt = .now
#if DEBUG
        if KeMotionLab.isolated { return }
#endif
        guard await Self.allowed() else {
            phase = .problem("要先在「设置 › 柯」里打开麦克风")
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .voiceChat,
                                    options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            phase = .problem("麦克风没打开")
        }
    }

    func hangUp() {
        turn?.cancel()
#if DEBUG
        if KeMotionLab.isolated { phase = .idle; return }
#endif
        stopEars()
        player?.stop()
        synth.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        phase = .idle
    }

    // MARK: 她说话

    func beginTalking() {
        guard phase != .waiting, phase != .listening else { return }
#if DEBUG
        if KeMotionLab.isolated {
            turn?.cancel()
            heard = ""
            phase = .listening
            return
        }
#endif
        // 她一开口，柯这句就让给她
        player?.stop()
        synth.stopSpeaking(at: .immediate)
        heard = ""
        phase = .listening
        // 12-23：耳朵换成腾讯云（微信那家）。按住时只录音，松开整段交给服务器认字
        Task { [weak self] in
            guard let self else { return }
            let ok = await self.ears.start()
            if !ok { self.phase = .problem("麦克风没打开") }
            else if self.phase != .listening { self.ears.cancel() }   // 一按就松了
        }
    }

    func endTalking() {
        guard phase == .listening else { return }
#if DEBUG
        if KeMotionLab.isolated {
            phase = .waiting
            turn = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(850))
                guard !Task.isCancelled else { return }
                self?.keLine = "我在。你慢慢说。"
                self?.phase = .speaking
                try? await Task.sleep(for: .milliseconds(1650))
                guard !Task.isCancelled else { return }
                self?.phase = .idle
            }
            return
        }
#endif
        guard let take = ears.stop() else {
            phase = .idle   // 太短，当没说
            return
        }
        phase = .waiting
        heard = "……"
        turn = Task { [weak self] in
            guard let self else { return }
            let audio = (try? Data(contentsOf: take.url)) ?? Data()
            try? FileManager.default.removeItem(at: take.url)
            let said = ((try? await self.api.voiceRecognize(audio)) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !Task.isCancelled else { return }
            // callhome 2.6：咳一声、嗯一下不算一句
            guard said.filter({ $0.isLetter || $0.isNumber }).count >= 2 else {
                self.phase = .problem(said.isEmpty ? "没听清，再说一次" : "我在听，接着说")
                return
            }
            self.heard = said
            await self.ask(said)
        }
    }

    private func stopEars() {
        ears.cancel()
    }

    // MARK: 交给柯

    private func ask(_ text: String) async {
        phase = .waiting
        keLine = ""
        let before = Set(vm.messages.map(\.id))
        await vm.send(text)
        let sentAt = Date()
        var reply = ""
        while !Task.isCancelled, Date().timeIntervalSince(sentAt) < 150 {
            let fresh = vm.messages.filter { !before.contains($0.id) && $0.sender == .ke }
            if !vm.isSending, !fresh.isEmpty, fresh.allSatisfy({ !$0.isStreaming }) {
                reply = fresh.map(\.text).joined(separator: "\n")
                break
            }
            // 早就发完了却一条回话都没有：多半是没发出去
            if !vm.isSending, fresh.isEmpty, Date().timeIntervalSince(sentAt) > 10 { break }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        guard !Task.isCancelled else { return }
        let line = Self.spoken(reply)
        guard !line.isEmpty else {
            // callhome 2.7：柯这轮只发了表情或卡片，电话里不能没声
            phase = .problem(reply.isEmpty ? "柯那边没接上，再说一次试试" : "柯发了张卡片，回聊天里看")
            return
        }
        keLine = line
        await speak(line)
    }

    // MARK: 柯说话

    private func speak(_ line: String) async {
        phase = .speaking
        if let data = try? await api.voiceSpeech(line), !Task.isCancelled,
           let player = try? AVAudioPlayer(data: data) {
            self.player = player
            player.delegate = self
            player.play()
            return
        }
        guard !Task.isCancelled else { return }
        let utterance = AVSpeechUtterance(string: line)
        utterance.voice = Self.fallbackVoice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        utterance.pitchMultiplier = 0.9
        synth.speak(utterance)
    }

    private func finishedSpeaking() {
        if phase == .speaking { phase = .idle }
    }

    /// 没配嗓子时的退路：iPhone 里装了的中文男声优先，没有就用默认中文
    private static let fallbackVoice: AVSpeechSynthesisVoice? = {
        let zh = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("zh-CN") }
        let male = zh.filter { $0.gender == .male }
        return male.max { $0.quality.rawValue < $1.quality.rawValue }
            ?? zh.max { $0.quality.rawValue < $1.quality.rawValue }
            ?? AVSpeechSynthesisVoice(language: "zh-CN")
    }()

    /// callhome 2.3 / 2.9：括号里的动作、神态、暗号都不念
    nonisolated static func spoken(_ text: String) -> String {
        var s = text
        for pattern in [#"（[^）]*）"#, #"\([^)]*\)"#, #"\*[^*]*\*"#, #"【[^】]*】"#, #"⟪[^⟫]*⟫"#, #"〔[^〕]*〕"#] {
            s = s.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func allowed() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }
}

extension KeCallEngine: AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.finishedSpeaking() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finishedSpeaking() }
    }
}

// MARK: - 通话页

struct KeCallView: View {
    @StateObject private var call: KeCallEngine
    @Environment(\.dismiss) private var dismiss
    @AppStorage(CamelliaPalette.storageKey) private var savedPalette = CamelliaPalette.defaultPalette.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var pressing = false

    init(vm: ChatViewModel, api: APIClient) {
        _call = StateObject(wrappedValue: KeCallEngine(vm: vm, api: api))
    }

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Text("柯")
                    .font(Ink.song(32))
                    .foregroundStyle(Ink.primary)
                    .accessibilityAddTraits(.isHeader)
                TimelineView(.periodic(from: call.startedAt, by: 1)) { context in
                    Text(Self.clock(context.date.timeIntervalSince(call.startedAt)))
                        .font(Ink.song(15))
                        .monospacedDigit()
                        .foregroundStyle(Ink.secondary)
                }
            }
            .padding(.top, 32)

            Spacer(minLength: 0)
            CallLight(phase: call.phase)
                .frame(maxWidth: 288, maxHeight: 320)
            Text(caption)
                .font(Ink.song(18))
                .foregroundStyle(captionIsKe ? Ink.primary : Ink.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(4).minimumScaleFactor(0.82)
                .lineSpacing(6)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 32)
                .animation(.easeOut(duration: 0.2), value: caption)

            Spacer(minLength: 0)

            talkButton

            Button {
                call.hangUp()
                dismiss()
            } label: {
                Image(systemName: "phone.down.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(Ink.accent))
            }
            .accessibilityLabel("挂断")
#if DEBUG
            if KeMotionLab.isolated {
                Text("通话演示 · 麦克风未开启")
                    .font(KeFont.body(12)).foregroundStyle(Ink.secondary)
                    .padding(.bottom, 16)
            } else {
                Color.clear.frame(height: 12)
            }
#else
            Color.clear.frame(height: 12)
#endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CamelliaPalette.resolve(savedPalette).paper.ignoresSafeArea())
        .task {
            await call.pickUp()
#if DEBUG
            if KeMotionLab.reel {
                do {
                    try await Task.sleep(for: .milliseconds(1400))
                    pressing = true
                    call.beginTalking()
                    try await Task.sleep(for: .milliseconds(1800))
                    pressing = false
                    call.endTalking()
                    try await Task.sleep(for: .milliseconds(2900))
                    dismiss()
                } catch { return }
            }
#endif
        }
        .onDisappear { call.hangUp() }
    }

    private var talkButton: some View {
        Text(pressing ? "松开发给柯" : "按住说话")
            .font(Ink.song(16))
            .foregroundStyle(pressing ? .white : Ink.primary)
            .frame(width: 184, height: 56)
            .background(Capsule().fill(pressing ? Ink.accent : Color.white.opacity(0.78)))
            .overlay(Capsule().stroke(Ink.line, lineWidth: 1))
            .scaleEffect(pressing ? 1.06 : 1)
            .animation(reduced ? nil : .spring(response: 0.25), value: pressing)
            .opacity(call.phase == .waiting ? 0.4 : 1)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard !pressing, call.phase != .waiting else { return }
                        pressing = true
                        call.beginTalking()
                    }
                    .onEnded { _ in
                        guard pressing else { return }
                        pressing = false
                        call.endTalking()
                    }
            )
            .accessibilityLabel("按住说话")
            .accessibilityIdentifier("motion-talk")
            .accessibilityAddTraits(.isButton)
    }

    private var captionIsKe: Bool { call.phase == .speaking }

    private var caption: String {
        switch call.phase {
        case .idle: call.keLine.isEmpty ? "按住下面说话，松开柯就听到了" : call.keLine
        case .listening: call.heard.isEmpty ? "在听……" : call.heard
        case .waiting: call.heard.isEmpty || call.heard == "……" ? "在听你说了什么……" : "柯在想……"
        case .speaking: call.keLine
        case .problem(let why): why
        }
    }

    private static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
