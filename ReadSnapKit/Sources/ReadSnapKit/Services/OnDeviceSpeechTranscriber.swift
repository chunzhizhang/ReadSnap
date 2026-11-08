import Foundation
import Speech

/// 仅主 App 使用：本地 SFSpeechRecognizer 转写音频文件。
public enum OnDeviceSpeechTranscriber {
    public enum TranscribeError: Error {
        case notAuthorized
        case recognizerUnavailable
        case emptyResult
    }

    public static func transcribe(fileURL: URL, localeIdentifier: String = "zh-CN") async throws -> String {
        let auth = await withCheckedContinuation { (cont: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        guard auth == .authorized else { throw TranscribeError.notAuthorized }

        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier)),
              recognizer.isAvailable else {
            throw TranscribeError.recognizerUnavailable
        }

        let request = SFSpeechURLRecognitionRequest(url: fileURL)
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        request.shouldReportPartialResults = false

        let text = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            var settled = false
            recognizer.recognitionTask(with: request) { result, error in
                guard !settled else { return }
                if let error {
                    settled = true
                    continuation.resume(throwing: error)
                    return
                }
                guard let result, result.isFinal else { return }
                settled = true
                let formatted = result.bestTranscription.formattedString
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: formatted)
            }
        }

        guard !text.isEmpty else { throw TranscribeError.emptyResult }
        return text
    }
}
