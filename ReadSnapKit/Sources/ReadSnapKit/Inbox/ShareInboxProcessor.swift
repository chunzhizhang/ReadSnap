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
                try await ingest(item, into: modelContext)
            } catch {
                // 单条失败不阻塞其余；图片失败时尝试把文件留在 Inbox 便于排查
                print("[ShareInboxProcessor] failed \(item.id): \(error)")
            }
        }
        try? modelContext.save()
    }

    private static func ingest(_ item: ShareInboxItem, into context: ModelContext) async throws {
        switch item.kind {
        case .text:
            let text = (item.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            let inferred = SourceInference.infer(
                hostBundleID: nil,
                hostAppName: item.hostAppName,
                textSample: text,
                isImage: false
            )
            let note = Note(
                createdAt: item.createdAt,
                sourceText: text,
                tags: inferred.tags.isEmpty ? ["未命名摘录"] : inferred.tags,
                source: inferred.sourceName
            )
            context.insert(note)

        case .image:
            guard let relative = item.imageRelativePath,
                  let fileURL = AppGroup.absoluteURL(forRelativePath: relative),
                  FileManager.default.fileExists(atPath: fileURL.path) else {
                return
            }

            // 先 OCR（主 App 内存充足），再挪到永久目录
            var ocrText = ""
            if let image = UIImage(contentsOfFile: fileURL.path) {
                ocrText = (try? await OCRService.recognize(image: image)) ?? ""
            }

            let permanentPath = try ImageStore.promoteFromInbox(relativePath: relative)
            let inferred = SourceInference.infer(
                hostBundleID: nil,
                hostAppName: item.hostAppName,
                textSample: ocrText.isEmpty ? nil : ocrText,
                isImage: true
            )

            let note = Note(
                createdAt: item.createdAt,
                sourceText: ocrText.isEmpty ? "（未能识别文字，可手动编辑）" : ocrText,
                imagePath: permanentPath,
                tags: inferred.tags.isEmpty ? ["未命名截图"] : inferred.tags,
                source: inferred.sourceName
            )
            context.insert(note)
        }
    }
}
