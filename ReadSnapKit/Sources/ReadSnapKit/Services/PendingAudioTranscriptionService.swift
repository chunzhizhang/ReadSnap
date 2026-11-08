import Foundation
import SwiftData
import UserNotifications
import ReadSnapShareSupport

/// 主 App 启动时：查找 audioPath 且 thoughts 为空的笔记 → 本地转写 → 通知。
@MainActor
public enum PendingAudioTranscriptionService {
    public static func processPending(modelContext: ModelContext) async {
        let descriptor = FetchDescriptor<Note>(
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        guard let notes = try? modelContext.fetch(descriptor) else { return }
        let pending = notes.filter(\.needsAudioTranscription)
        guard !pending.isEmpty else { return }

        ShareInbox.appendDebug("transcription pending count=\(pending.count)")

        for note in pending {
            await transcribe(note: note, modelContext: modelContext)
        }
    }

    private static func transcribe(note: Note, modelContext: ModelContext) async {
        guard let relative = note.audioPath,
              let url = AppGroup.absoluteURL(forRelativePath: relative),
              FileManager.default.fileExists(atPath: url.path) else {
            ShareInbox.appendDebug("transcription skip note=\(note.id): missing audio file")
            // 无法转写时把键盘草稿落盘，避免永远卡住
            flushKeyboardDraft(note)
            note.audioPath = nil
            try? modelContext.save()
            return
        }

        do {
            let text = try await OnDeviceSpeechTranscriber.transcribe(fileURL: url)
            note.thoughts.append(Thought(text: text, isVoice: true))
            flushKeyboardDraft(note)
            try modelContext.save()
            ShareInbox.appendDebug("transcription ok note=\(note.id) chars=\(text.count)")
            postLocalNotification(body: "语音已转写完成")
        } catch {
            // 保留 audioPath + 空 thoughts，下次进 App 再试
            ShareInbox.appendDebug("transcription failed note=\(note.id): \(error)")
        }
    }

    private static func flushKeyboardDraft(_ note: Note) {
        if let draft = note.pendingKeyboardThought?.trimmingCharacters(in: .whitespacesAndNewlines),
           !draft.isEmpty {
            note.thoughts.append(Thought(text: draft, isVoice: false))
        }
        note.pendingKeyboardThought = nil
    }

    private static func postLocalNotification(body: String) {
        let content = UNMutableNotificationContent()
        content.title = "ReadSnap"
        content.body = body
        content.sound = .default
        content.categoryIdentifier = ShareInbox.transcriptionDoneCategory

        let request = UNNotificationRequest(
            identifier: "transcription-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                ShareInbox.appendDebug("transcription notify error: \(error.localizedDescription)")
            }
        }
    }
}
