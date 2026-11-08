import Foundation
import SwiftUI
import SwiftData
import UIKit
import ShiguangKit

@Observable
@MainActor
final class CapturePanelModel {
    enum Mode {
        case text
        case image
    }

    var mode: Mode = .text
    var previewText: String = ""
    var previewImage: UIImage?
    var ocrText: String = ""
    var isRecognizing = false
    var recognitionFailed = false
    var thoughtText: String = ""
    var inferred: InferredSource = InferredSource(sourceName: "选中文本", kind: .text)
    var manualTag: String = ""
    var isSaving = false
    var errorMessage: String?

    private var ocrTask: Task<Void, Never>?
    private let container: ModelContainer

    init(container: ModelContainer) {
        self.container = container
    }

    func configureText(_ text: String, hostBundleID: String?, hostAppName: String?) {
        mode = .text
        previewText = text
        ocrText = text
        isRecognizing = false
        inferred = SourceInference.infer(
            hostBundleID: hostBundleID,
            hostAppName: hostAppName,
            textSample: text,
            isImage: false
        )
    }

    func configureImage(_ image: UIImage, hostBundleID: String?, hostAppName: String?) {
        mode = .image
        previewImage = image
        ocrText = ""
        isRecognizing = true
        recognitionFailed = false
        inferred = SourceInference.infer(
            hostBundleID: hostBundleID,
            hostAppName: hostAppName,
            textSample: nil,
            isImage: true
        )
        startOCR(image)
    }

    private func startOCR(_ image: UIImage) {
        ocrTask?.cancel()
        ocrTask = Task {
            do {
                let text = try await OCRService.recognize(image: image)
                guard !Task.isCancelled else { return }
                ocrText = text
                isRecognizing = false
                // 用 OCR 结果再猜一次书名
                let refreshed = SourceInference.infer(
                    hostBundleID: nil,
                    hostAppName: inferred.sourceName,
                    textSample: text,
                    isImage: true
                )
                if inferred.bookTitle == nil, let book = refreshed.bookTitle {
                    var next = inferred
                    next.bookTitle = book
                    inferred = next
                }
            } catch {
                guard !Task.isCancelled else { return }
                isRecognizing = false
                recognitionFailed = true
                ocrText = ""
            }
        }
    }

    var displayTags: [String] {
        var tags = inferred.tags
        if tags.isEmpty, !manualTag.isEmpty {
            // keep empty until manual
        }
        let extra = manualTag.trimmingCharacters(in: .whitespacesAndNewlines)
        if !extra.isEmpty {
            let normalized = extra.hasPrefix("#") ? String(extra.dropFirst()) : extra
            if !tags.contains(where: { $0 == normalized || $0 == "《\(normalized)》" || $0 == normalized }) {
                tags.append(normalized.hasPrefix("《") ? normalized : normalized)
            }
        }
        return tags
    }

    /// 保存笔记；若 OCR 仍在进行则短暂等待
    func save() async -> Bool {
        isSaving = true
        defer { isSaving = false }

        if mode == .image, isRecognizing {
            // 最多再等 2.5 秒，避免卡住阅读场景
            let deadline = Date().addingTimeInterval(2.5)
            while isRecognizing, Date() < deadline {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }

        let sourceText: String?
        switch mode {
        case .text:
            sourceText = previewText
        case .image:
            if !ocrText.isEmpty {
                sourceText = ocrText
            } else if isRecognizing || recognitionFailed {
                sourceText = "（OCR 未完成，打开拾光后可手动编辑）"
            } else {
                sourceText = nil
            }
        }

        var imagePath: String?
        if mode == .image, let image = previewImage {
            do {
                imagePath = try ImageStore.save(image)
            } catch {
                errorMessage = "截图保存失败：\(error.localizedDescription)"
                return false
            }
        }

        var tags = displayTags
        if tags.isEmpty {
            tags = mode == .image ? ["未命名截图"] : ["未命名摘录"]
        }

        let note = Note(
            sourceText: sourceText,
            imagePath: imagePath,
            tags: tags,
            source: inferred.sourceName
        )

        let thought = thoughtText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !thought.isEmpty {
            note.thoughts = [Thought(text: thought, isVoice: false)]
        }

        let context = ModelContext(container)
        context.insert(note)
        do {
            try context.save()
            return true
        } catch {
            errorMessage = "保存失败：\(error.localizedDescription)"
            return false
        }
    }
}
