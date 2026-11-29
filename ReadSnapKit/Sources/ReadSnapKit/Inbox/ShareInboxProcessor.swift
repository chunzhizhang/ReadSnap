import Foundation
import SwiftData
import UIKit
import ReadSnapShareSupport

/// 主 App 消费 Share Extension 暂存队列：OCR + 写入 SwiftData。
@MainActor
public enum ShareInboxProcessor {
    /// - Returns: 是否因免费版条数上限被拦住（剩余条目已 requeue）
    @discardableResult
    public static func processPending(modelContext: ModelContext) async -> Bool {
        let items = ShareInbox.takeAll()
        guard !items.isEmpty else { return false }

        var blocked = false
        var remaining: [ShareInboxItem] = []

        for (index, item) in items.enumerated() {
            let countable = countableNoteCount(in: modelContext)
            if !LicenseGate.canCreateNote(currentCount: countable) {
                remaining = Array(items[index...])
                blocked = true
                ShareInbox.appendDebug("ingest blocked by free limit at \(countable)/\(LicenseGate.freeNoteLimit)")
                break
            }

            do {
                _ = try await ingest(item, into: modelContext)
            } catch {
                print("[ShareInboxProcessor] failed \(item.id): \(error)")
                ShareInbox.appendDebug("ingest failed \(item.id): \(error)")
            }
        }

        try? modelContext.save()

        if !remaining.isEmpty {
            ShareInbox.requeue(remaining)
            LicenseGate.markPendingPaywall(.freeLimit)
        }

        // 刷新 Extension 用的计数缓存
        LicenseGate.setCachedNoteCount(countableNoteCount(in: modelContext))
        return blocked
    }

    public static func countableNoteCount(in context: ModelContext) -> Int {
        let descriptor = FetchDescriptor<Note>(
            predicate: #Predicate { $0.isTutorial == false }
        )
        return (try? context.fetchCount(descriptor)) ?? 0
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

            // suggestedName 清洗标签优先；没有则只靠 OCR 书名 / 来源 chip 兜底
            var tags = inferred.tags
            if let suggested = item.suggestedTag?.trimmingCharacters(in: .whitespacesAndNewlines),
               !suggested.isEmpty,
               !tags.contains(suggested) {
                tags.insert(suggested, at: 0)
            }

            note = Note(
                createdAt: item.createdAt,
                title: item.title,
                sourceText: ocrText.isEmpty ? nil : ocrText,
                imagePath: permanentPath,
                tags: tags,
                source: inferred.sourceName
            )
            context.insert(note)
        }

        // 无面板标题时保持 nil：列表用 firstClause 派生展示，绝不把原文写进 title

        if let thought = item.userThought?.trimmingCharacters(in: .whitespacesAndNewlines),
           !thought.isEmpty {
            note.thoughts.append(Thought(text: thought))
        }

        Note.dismissTutorials(in: context)
        return note
    }

    public enum ProcessorError: Error {
        case emptyContent
        case missingImage
    }
}
