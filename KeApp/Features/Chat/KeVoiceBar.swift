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
    @EnvironmentObject private var theme: Theme
    @ObservedObject private var player = KeVoicePlayer.shared

    var body: some View {
        let seconds = KeVoicePlayer.estimatedSeconds(text)
        let playing = player.playingKey == key
        let loading = player.loadingKey == key
        Button {
            player.toggle(key: key, text: text)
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
        .accessibilityLabel(playing ? "停止播放柯的语音" : "播放柯的语音，\(seconds) 秒")
    }

    /// 1 秒 96 点宽，60 秒以上封顶 208
    static func width(_ seconds: Int) -> CGFloat {
        96 + CGFloat(min(seconds, 60)) / 60 * 112
    }
}
