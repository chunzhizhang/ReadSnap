//
//  VoiceCaptureService.swift
//  ReadSnap — 仅主 App 使用（详情页等）；Share Extension 用 ExtensionAudioRecorder
//

import Foundation
import AVFoundation
import ReadSnapKit

@MainActor
@Observable
final class VoiceCaptureService {
    enum State: Equatable {
        case idle
        case recording(seconds: Int)
        case transcribing
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var transcript: String = ""

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var elapsed = 0
    private var recordingURL: URL?

    var isRecording: Bool {
        if case .recording = state { return true }
        return false
    }

    func toggle() {
        switch state {
        case .recording:
            Task { _ = await stopAndTranscribe() }
        case .idle, .failed:
            beginRecording()
        case .transcribing:
            break
        }
    }

    func beginRecording() {
        guard !isRecording else { return }
        if case .transcribing = state { return }
        startRecording()
    }

    @discardableResult
    func stopAndTranscribe() async -> String {
        stopTimer()
        recorder?.stop()
        recorder = nil
        state = .transcribing

        guard let url = recordingURL else {
            state = .failed("录音文件丢失")
            return ""
        }
        recordingURL = nil

        do {
            let text = try await OnDeviceSpeechTranscriber.transcribe(fileURL: url)
            transcript = text
            state = .idle
            try? FileManager.default.removeItem(at: url)
            return text
        } catch {
            state = .failed("转写失败：\(error.localizedDescription)")
            try? FileManager.default.removeItem(at: url)
            return ""
        }
    }

    func reset() {
        stopTimer()
        recorder?.stop()
        recorder = nil
        if let url = recordingURL {
            try? FileManager.default.removeItem(at: url)
        }
        recordingURL = nil
        transcript = ""
        state = .idle
        elapsed = 0
    }

    private func startRecording() {
        Task {
            do {
                let micOK = await requestMicrophone()
                guard micOK else {
                    state = .failed("需要麦克风权限才能录音")
                    return
                }

                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
                try session.setActive(true, options: .notifyOthersOnDeactivation)

                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("readsnap-voice-\(UUID().uuidString).m4a")
                let settings: [String: Any] = [
                    AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                    AVSampleRateKey: 16000,
                    AVNumberOfChannelsKey: 1,
                    AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
                ]
                let recorder = try AVAudioRecorder(url: url, settings: settings)
                guard recorder.record() else {
                    state = .failed("无法启动录音机")
                    return
                }
                self.recorder = recorder
                self.recordingURL = url
                self.elapsed = 0
                self.state = .recording(seconds: 0)
                self.timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                    Task { @MainActor in
                        guard let self else { return }
                        self.elapsed += 1
                        self.state = .recording(seconds: self.elapsed)
                    }
                }
            } catch {
                state = .failed("无法开始录音：\(error.localizedDescription)")
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func requestMicrophone() async -> Bool {
        await withCheckedContinuation { cont in
            AVAudioApplication.requestRecordPermission { allowed in
                cont.resume(returning: allowed)
            }
        }
    }
}
