import Foundation
import Combine
import AVFoundation
import ReadSnapShareSupport

/// Share Extension 内录音（仅 AVAudioRecorder，不做 Speech）。
@MainActor
final class ExtensionAudioRecorder: NSObject, ObservableObject {
    enum Phase: Equatable {
        case idle
        case recording(seconds: Int)
        case recorded(seconds: Int)
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    /// 录完后的 App Group 内文件；取消/重录会清掉
    private(set) var finishedFileURL: URL?

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var elapsed = 0
    private var activeURL: URL?

    var isRecording: Bool {
        if case .recording = phase { return true }
        return false
    }

    var hasRecording: Bool {
        finishedFileURL != nil
    }

    var displaySeconds: Int {
        switch phase {
        case .recording(let s), .recorded(let s): return s
        default: return 0
        }
    }

    func toggleOrStart() {
        switch phase {
        case .recording:
            stop()
        case .idle, .failed, .recorded:
            start()
        }
    }

    func start() {
        discardFile()
        phase = .idle

        Task { @MainActor in
            do {
                let allowed = await requestMic()
                guard allowed else {
                    phase = .failed("需要麦克风权限才能录音")
                    ShareInbox.appendDebug("ext recorder mic denied")
                    return
                }

                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
                try session.setActive(true, options: .notifyOthersOnDeactivation)

                guard let dir = AppGroup.inboxDirectory else {
                    phase = .failed("App Group 不可用")
                    return
                }
                let url = dir.appendingPathComponent("voice-ext-\(UUID().uuidString).m4a")
                let settings: [String: Any] = [
                    AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                    AVSampleRateKey: 16000,
                    AVNumberOfChannelsKey: 1,
                    AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
                ]
                let recorder = try AVAudioRecorder(url: url, settings: settings)
                recorder.delegate = self
                guard recorder.record() else {
                    phase = .failed("无法启动录音（扩展可能无权使用麦克风）")
                    ShareInbox.appendDebug("ext recorder.record() returned false")
                    return
                }

                self.recorder = recorder
                self.activeURL = url
                self.elapsed = 0
                self.phase = .recording(seconds: 0)
                ShareInbox.appendDebug("ext recorder started \(url.lastPathComponent)")

                self.timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                    Task { @MainActor in
                        guard let self, self.isRecording else { return }
                        self.elapsed += 1
                        self.phase = .recording(seconds: self.elapsed)
                    }
                }
            } catch {
                phase = .failed("无法开始录音：\(error.localizedDescription)")
                ShareInbox.appendDebug("ext recorder error: \(error.localizedDescription)")
            }
        }
    }

    func stop() {
        guard isRecording else { return }
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        recorder = nil
        finishedFileURL = activeURL
        activeURL = nil
        phase = .recorded(seconds: elapsed)
        ShareInbox.appendDebug("ext recorder stopped secs=\(elapsed) file=\(finishedFileURL?.lastPathComponent ?? "nil")")
    }

    func reset() {
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        recorder = nil
        discardFile()
        activeURL = nil
        elapsed = 0
        phase = .idle
    }

    /// 保存前：若仍在录则先停
    func prepareFileForSave() -> URL? {
        if isRecording { stop() }
        return finishedFileURL
    }

    private func discardFile() {
        if let url = finishedFileURL {
            try? FileManager.default.removeItem(at: url)
        }
        if let url = activeURL {
            try? FileManager.default.removeItem(at: url)
        }
        finishedFileURL = nil
    }

    private func requestMic() async -> Bool {
        await withCheckedContinuation { cont in
            AVAudioApplication.requestRecordPermission { allowed in
                cont.resume(returning: allowed)
            }
        }
    }
}

extension ExtensionAudioRecorder: AVAudioRecorderDelegate {
    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        let message = error?.localizedDescription ?? "编码失败"
        Task { @MainActor in
            self.phase = .failed(message)
            ShareInbox.appendDebug("ext recorder encode error: \(message)")
        }
    }
}
