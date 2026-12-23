import AVFoundation
import CryptoKit
import SwiftUI

// MARK: - 12-23 柯发语音条
// 她在设置里开「柯发语音条」：柯的每个气泡上面变成微信那样的语音条，文字留在下面。
// 点一下才配音（服务器 /api/voice/tts，她 12-23 定的 Q2 嗓子），配好的存在手机里，再听不花钱；
// 服务器给不了就用 iPhone 自带中文声音念，不让她点了没声。

enum KeVoiceBubbles {
    static let storageKey = "ke.voiceBubbles.on"
}

@MainActor
final class KeVoicePlayer: NSObject, ObservableObject {
    static let shared = KeVoicePlayer()

    @Published private(set) var playingKey: String?
    @Published private(set) var loadingKey: String?
    /// 聊天页出现时按当前这条线设好（测试1 的路径跟主站不同）
    var api: APIClient?

    private var player: AVAudioPlayer?
    private let synth = AVSpeechSynthesizer()
    private var job: Task<Void, Never>?

    override private init() {
        super.init()
        synth.delegate = self
    }

    func toggle(key: String, text: String) {
        if playingKey == key || loadingKey == key {
            stop()
            return
        }
        stop()
        let line = KeCallEngine.spoken(text)
        guard !line.isEmpty else { return }
        loadingKey = key
        job = Task { [weak self] in
            guard let self else { return }
            let data = await self.audio(for: line)
            guard !Task.isCancelled, self.loadingKey == key else { return }
            self.loadingKey = nil
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try? AVAudioSession.sharedInstance().setActive(true)
            if let data, let player = try? AVAudioPlayer(data: data) {
                self.player = player
                player.delegate = self
                player.play()
            } else {
                let utterance = AVSpeechUtterance(string: line)
                utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
                utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
                self.synth.speak(utterance)
            }
            self.playingKey = key
        }
    }

    /// 她自己的语音条：直接播本机录音
    func toggleFile(key: String, url: URL) {
        if playingKey == key { stop(); return }
        stop()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        guard let player = try? AVAudioPlayer(contentsOf: url) else { return }
        self.player = player
        player.delegate = self
        player.play()
        playingKey = key
    }

    func stop() {
        job?.cancel()
        player?.stop()
        synth.stopSpeaking(at: .immediate)
        playingKey = nil
        loadingKey = nil
    }

    /// 手机里有就直接用；没有问服务器要，要到了存下来
    private func audio(for line: String) async -> Data? {
        let file = Self.cacheURL(for: line)
        if let data = try? Data(contentsOf: file), !data.isEmpty { return data }
        guard let api, let data = try? await api.voiceSpeech(line) else { return nil }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
        return data
    }

    private static func cacheURL(for line: String) -> URL {
        let digest = SHA256.hash(data: Data(line.utf8)).map { String(format: "%02x", $0) }.joined()
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("ke-voice", isDirectory: true).appendingPathComponent(digest + ".mp3")
    }

    /// 还没配音就得画出长短：按她定的语速（0.9）大约每秒四个字
    nonisolated static func estimatedSeconds(_ text: String) -> Int {
        max(1, Int((Double(KeCallEngine.spoken(text).count) / 4.0).rounded()))
    }

    private func finished() {
        playingKey = nil
    }
}

extension KeVoicePlayer: AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.finished() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finished() }
    }
}

/// 气泡里那一条：▶ 波纹 秒数；长短跟着秒数走，像微信
struct KeVoiceBar: View {
    let key: String
    let text: String
    let ink: Color
    /// 她自己的语音条：放本机录音、秒数是真的
    var file: URL? = nil
    var realSeconds: Int? = nil
    @EnvironmentObject private var theme: Theme
    @ObservedObject private var player = KeVoicePlayer.shared

    var body: some View {
        let seconds = realSeconds ?? KeVoicePlayer.estimatedSeconds(text)
        let playing = player.playingKey == key
        let loading = player.loadingKey == key
        Button {
            if let file { player.toggleFile(key: key, url: file) } else { player.toggle(key: key, text: text) }
        } label: {
            HStack(spacing: 8) {
                Group {
                    if loading {
                        ProgressView().controlSize(.mini).tint(ink)
                    } else {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .font(theme.font.voiceBarIcon)
                    }
                }
                .frame(width: 16, height: 16)
                Image(systemName: "waveform")
                    .font(theme.font.voiceBarWave)
                    .symbolEffect(.variableColor.iterative, isActive: playing)
                Spacer(minLength: 0)
                Text("\(seconds)″")
                    .font(theme.font.voiceBarSeconds)
            }
            .foregroundStyle(ink)
            .frame(width: Self.width(seconds), alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playing ? "停止播放语音" : "播放语音，\(seconds) 秒")
    }

    /// 1 秒 96 点宽，60 秒以上封顶 208
    static func width(_ seconds: Int) -> CGFloat {
        96 + CGFloat(min(seconds, 60)) / 60 * 112
    }
}

// MARK: - 12-23 她发语音条 / 电话里说话：录一段 16k 单声道 m4a，交给服务器（腾讯云）认成字

@MainActor
final class KeVoiceRecorder: NSObject {
    private var recorder: AVAudioRecorder?
    private(set) var startedAt: Date?
    /// 一句话识别最长 60 秒
    static let maxSeconds: TimeInterval = 59

    func start() async -> Bool {
        guard await AVAudioApplication.requestRecordPermission() else { return false }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .voiceChat,
                                    options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP])
            try session.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("ke-rec-\(UUID().uuidString).m4a")
            let recorder = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 32_000,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ])
            guard recorder.record(forDuration: Self.maxSeconds) else { return false }
            self.recorder = recorder
            startedAt = .now
            return true
        } catch {
            print("[voice] 录音没开起来：\(error)")
            return false
        }
    }

    /// 停下，返回录好的文件和秒数；太短（不到 0.6 秒）当没说
    func stop() -> (url: URL, seconds: Int)? {
        guard let recorder else { return nil }
        let seconds = recorder.currentTime
        recorder.stop()
        self.recorder = nil
        guard seconds >= 0.6 else {
            try? FileManager.default.removeItem(at: recorder.url)
            return nil
        }
        return (recorder.url, max(1, Int(seconds.rounded())))
    }

    func cancel() {
        recorder?.stop()
        if let url = recorder?.url { try? FileManager.default.removeItem(at: url) }
        recorder = nil
    }
}

/// 她的语音条存在本机：消息的 clientID → 录音文件、秒数。柯那边收到的是转好的字。
enum KeVoiceNotes {
    private static let defaultsKey = "ke.voiceNotes.v1"

    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ke-voice-notes", isDirectory: true)
    }

    static func keep(_ recording: URL, seconds: Int, clientID: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent(clientID + ".m4a")
        try? FileManager.default.removeItem(at: target)
        try? FileManager.default.moveItem(at: recording, to: target)
        var all = UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: Int] ?? [:]
        all[clientID] = seconds
        UserDefaults.standard.set(all, forKey: defaultsKey)
    }

    static func note(for message: Message) -> (url: URL, seconds: Int)? {
        guard message.sender == .me, let clientID = message.clientID,
              let seconds = (UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: Int])?[clientID] else { return nil }
        let url = folder.appendingPathComponent(clientID + ".m4a")
        return FileManager.default.fileExists(atPath: url.path) ? (url, seconds) : nil
    }
}
