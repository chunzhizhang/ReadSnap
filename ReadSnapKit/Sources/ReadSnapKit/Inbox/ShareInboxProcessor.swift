import Foundation
import SwiftData
import UIKit
import ReadSnapShareSupport

/// 主 App 消费 Share Extension 暂存队列：OCR + 写入 SwiftData。
@MainActor
public enum ShareInboxProcessor {
    public static func processPending(modelContext: ModelContext) async {
        let items = ShareInbox.takeAll()
        guard !items.isEmpty else { return }

        for item in items {
            do {
                _ = try await ingest(item, into: modelContext)
            } catch {
                print("[ShareInboxProcessor] failed \(item.id): \(error)")
                ShareInbox.appendDebug("ingest failed \(item.id): \(error)")
            }
        }
        try? modelContext.save()
    }

    private static func ingest(
        _ item: ShareInboxItem,
        into context: ModelContext
    ) async throws -> Note {
        let note: Note
        switch item.kind {
        case .text:
            let text = (item.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                throw ProcessorError.emptyContent
            }
            let inferred = SourceInference.infer(
                hostBundleID: nil,
                hostAppName: item.hostAppName,
                textSample: text,
                isImage: false
            )
            note = Note(
                createdAt: item.createdAt,
                title: item.title,
                sourceText: text,
                tags: inferred.tags,
                source: inferred.sourceName
            )
            context.insert(note)

        case .image:
            guard let relative = item.imageRelativePath,
                  let fileURL = AppGroup.absoluteURL(forRelativePath: relative),
                  FileManager.default.fileExists(atPath: fileURL.path) else {
                throw ProcessorError.missingImage
            }

            var ocrText = ""
            if let image = UIImage(contentsOfFile: fileURL.path) {
                // recognize 内部已 cleanOCRText；再兜底一次保证入库干净
                ocrText = ((try? await OCRService.recognize(image: image)) ?? "").cleanOCRText()
            }

            let permanentPath = try ImageStore.promoteFromInbox(relativePath: relative)
            let inferred = SourceInference.infer(
                hostBundleID: nil,
                hostAppName: item.hostAppName,
                textSample: ocrText.isEmpty ? nil : ocrText,
                isImage: true
            )

            note = Note(
                createdAt: item.createdAt,
                title: item.title,
                sourceText: ocrText.isEmpty ? nil : ocrText,
                imagePath: permanentPath,
                tags: inferred.tags,
                source: inferred.sourceName
            )
            context.insert(note)
        }

        if note.title == nil || note.title?.isEmpty == true {
            // 无面板标题时，从有效原文兜底；纯图不硬塞「未命名」
            if let src = note.sourceText, !src.isEmpty, !src.hasPrefix("（未能") {
                note.title = SmartSplit.split(src).title
            }
        }

        // 音频：晋升到 Audio/；有音频时不立刻写 thoughts，留给后台转写
        if let audioRel = item.audioRelativePath {
            let permanentAudio = try ImageStore.promoteAudioFromInbox(relativePath: audioRel)
            note.audioPath = permanentAudio
            note.pendingKeyboardThought = item.userThought
            // thoughts 保持空 → 主 App 启动转写任务可命中
        } else if let thought = item.userThought?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !thought.isEmpty {
            note.thoughts.append(Thought(text: thought, isVoice: false))
        }

        // 扩展麦克风被系统拦截时：标记主 App 补录
        if item.wantsVoiceCapture, note.audioPath == nil {
            note.needsInAppVoice = true
        }

        return note
    }

    public enum ProcessorError: Error {
        case emptyContent
        case missingImage
    }
}
