import AVFoundation
import SwiftUI

/// 12-23 她：手表也要能发语音、听柯的声音。
/// 点「说话」开始录（16k 单声道 m4a），再点一下停，交给服务器（腾讯云）认字；
/// 点柯的气泡，用他的嗓子念。
@MainActor
final class WatchVoice: NSObject, ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var playingID: Int?
    @Published private(set) var loadingID: Int?

    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?

    func startRecording() async -> Bool {
        guard await AVAudioApplication.requestRecordPermission() else { return false }
        stopPlaying()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default)
            try session.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("ke-watch-\(UUID().uuidString).m4a")
            let recorder = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 32_000,
            ])
            guard recorder.record(forDuration: 59) else { return false }
            self.recorder = recorder
            isRecording = true
            return true
        } catch {
            return false
        }
    }

    /// 停下，返回录音；不到半秒当没说
    func stopRecording() -> Data? {
        guard let recorder else { isRecording = false; return nil }
        let seconds = recorder.currentTime
        recorder.stop()
        self.recorder = nil
        isRecording = false
        defer { try? FileManager.default.removeItem(at: recorder.url) }
        guard seconds >= 0.5 else { return nil }
        return try? Data(contentsOf: recorder.url)
    }

    func toggle(_ message: WatchMessage, api: WatchAPI) {
        if playingID == message.id || loadingID == message.id { stopPlaying(); return }
        stopPlaying()
        loadingID = message.id
        Task {
            guard let data = try? await api.speech(message.text), loadingID == message.id else {
                if loadingID == message.id { loadingID = nil }
                return
            }
            loadingID = nil
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try? AVAudioSession.sharedInstance().setActive(true)
            guard let player = try? AVAudioPlayer(data: data) else { return }
            self.player = player
            player.delegate = self
            player.play()
            playingID = message.id
        }
    }

    func stopPlaying() {
        player?.stop()
        playingID = nil
        loadingID = nil
    }
}

extension WatchVoice: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.playingID = nil }
    }
}
