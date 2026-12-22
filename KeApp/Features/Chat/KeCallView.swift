import AVFoundation
import Speech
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
    private var heardFinal = false
    @Published private(set) var keLine = ""
    @Published private(set) var startedAt = Date()

    private let vm: ChatViewModel
    private let api: APIClient
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
    private let audio = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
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
        guard await Self.allowed() else {
            phase = .problem("要先在「设置 › 柯」里打开麦克风和语音识别")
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
        stopEars()
        player?.stop()
        synth.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        phase = .idle
    }

    // MARK: 她说话

    func beginTalking() {
        guard phase != .waiting else { return }
        // 她一开口，柯这句就让给她
        player?.stop()
        synth.stopSpeaking(at: .immediate)
        heard = ""
        heardFinal = false
        guard let recognizer, recognizer.isAvailable else {
            phase = .problem("这会儿听不了，网络好一点再试")
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.addsPunctuation = true
        // 12-22 她：电话里听得不准。苹果的听写不认识家里的词，给它一张生词表往上靠
        request.contextualStrings = Self.familyWords
        self.request = request

        let input = audio.inputNode
        // callhome 2.1：回声消除必须在取格式之前开；不吞错，关不上要知道
        do { try input.setVoiceProcessingEnabled(true) }
        catch { print("[call] 回声消除没开上：\(error)") }
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        audio.prepare()
        do { try audio.start() } catch {
            phase = .problem("麦克风没打开")
            return
        }
        task = recognizer.recognitionTask(with: request) { [weak self] result, _ in
            guard let result else { return }
            let text = result.bestTranscription.formattedString
            let final = result.isFinal
            Task { @MainActor in
                self?.heard = text
                if final { self?.heardFinal = true }
            }
        }
        phase = .listening
    }

    func endTalking() {
        guard phase == .listening else { return }
        request?.endAudio()
        // 最后几个字还在路上，等一下再收
        turn = Task { [weak self] in
            // 之前只等 0.6 秒，最后几个字常常还在路上。等它说「听完了」，最多 2.5 秒
            for _ in 0..<25 {
                guard let self, !Task.isCancelled, !self.heardFinal else { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            guard let self, !Task.isCancelled else { return }
            self.stopEars()
            let said = self.heard.trimmingCharacters(in: .whitespacesAndNewlines)
            // callhome 2.6：咳一声、嗯一下不算一句
            guard said.filter({ $0.isLetter || $0.isNumber }).count >= 2 else {
                self.phase = .idle
                return
            }
            await self.ask(said)
        }
    }

    private func stopEars() {
        if audio.isRunning { audio.stop() }
        audio.inputNode.removeTap(onBus: 0)
        task?.cancel()
        task = nil
        request = nil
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

    /// 家里常说、苹果听写不认识的词
    static let familyWords = [
        "柯", "崽崽", "爸比", "宝", "宝宝", "佳佳", "老公", "老婆", "亲亲", "抱抱", "mua",
        "记忆星河", "朋友圈", "日记", "塔罗", "转盘", "药盒", "小金鱼",
    ]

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
        let speech = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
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
            .padding(.top, 48)

            Spacer()

            Text(caption)
                .font(Ink.song(18))
                .foregroundStyle(captionIsKe ? Ink.primary : Ink.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(6)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 32)
                .animation(.easeOut(duration: 0.2), value: caption)

            Spacer()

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
            .padding(.bottom, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CamelliaPalette.resolve(savedPalette).paper.ignoresSafeArea())
        .task { await call.pickUp() }
        .onDisappear { call.hangUp() }
    }

    private var talkButton: some View {
        Text(pressing ? "松开发给柯" : "按住说话")
            .font(Ink.song(16))
            .foregroundStyle(pressing ? .white : Ink.primary)
            .frame(width: 160, height: 160)
            .background(Circle().fill(pressing ? Ink.accent : Color.white.opacity(0.55)))
            .overlay(Circle().stroke(Ink.line, lineWidth: 0.8))
            .scaleEffect(pressing ? 1.06 : 1)
            .animation(.spring(response: 0.25), value: pressing)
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
            .accessibilityAddTraits(.isButton)
    }

    private var captionIsKe: Bool { call.phase == .speaking }

    private var caption: String {
        switch call.phase {
        case .idle: call.keLine.isEmpty ? "按住下面说话，松开柯就听到了" : call.keLine
        case .listening: call.heard.isEmpty ? "在听……" : call.heard
        case .waiting: "柯在想……"
        case .speaking: call.keLine
        case .problem(let why): why
        }
    }

    private static func clock(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
