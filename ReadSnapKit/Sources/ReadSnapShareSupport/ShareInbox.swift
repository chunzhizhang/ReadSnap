import Foundation

/// Extension → 主 App 的轻量中转载荷。只 Codable + 文件路径；不做 OCR / Speech / SwiftData。
public struct ShareInboxItem: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case text
        case image
    }

    public let id: UUID
    public let createdAt: Date
    public let kind: Kind
    public let text: String?
    public let imageRelativePath: String?
    /// Extension 内录制的 m4a，相对 App Group 根目录
    public let audioRelativePath: String?
    public let hostAppName: String?
    /// 智能切分后的标题（≤15 字）
    public let title: String?
    public let userThought: String?
    /// 扩展无法录音时：标记主 App 打开后补录
    public let wantsVoiceCapture: Bool

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        kind: Kind,
        text: String? = nil,
        imageRelativePath: String? = nil,
        audioRelativePath: String? = nil,
        hostAppName: String? = nil,
        title: String? = nil,
        userThought: String? = nil,
        wantsVoiceCapture: Bool = false
    ) {
        self.id = id
        self.createdAt = createdAt
        self.kind = kind
        self.text = text
        self.imageRelativePath = imageRelativePath
        self.audioRelativePath = audioRelativePath
        self.hostAppName = hostAppName
        self.title = title
        self.userThought = userThought
        self.wantsVoiceCapture = wantsVoiceCapture
    }

    enum CodingKeys: String, CodingKey {
        case id, createdAt, kind, text, imageRelativePath, audioRelativePath
        case hostAppName, title, userThought, wantsVoiceCapture
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        kind = try c.decode(Kind.self, forKey: .kind)
        text = try c.decodeIfPresent(String.self, forKey: .text)
        imageRelativePath = try c.decodeIfPresent(String.self, forKey: .imageRelativePath)
        audioRelativePath = try c.decodeIfPresent(String.self, forKey: .audioRelativePath)
        hostAppName = try c.decodeIfPresent(String.self, forKey: .hostAppName)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        userThought = try c.decodeIfPresent(String.self, forKey: .userThought)
        wantsVoiceCapture = try c.decodeIfPresent(Bool.self, forKey: .wantsVoiceCapture) ?? false
    }
}

public enum ShareInbox {
    public static let queueKey = "pendingShareInboxItems"
    public static let debugLogKey = "shareExtensionDebugLog"
    public static let transcriptionDoneCategory = "READSNAP_TRANSCRIPTION_DONE"
    public static let voicePendingCategory = "READSNAP_VOICE_PENDING"

    // MARK: - Debug

    public static func appendDebug(_ message: String) {
        let line = "[\(timestamp())] \(message)"
        var lines = AppGroup.sharedDefaults.stringArray(forKey: debugLogKey) ?? []
        lines.append(line)
        if lines.count > 50 { lines.removeFirst(lines.count - 50) }
        AppGroup.sharedDefaults.set(lines, forKey: debugLogKey)
        AppGroup.sharedDefaults.synchronize()
        NSLog("[ReadSnapShare] %@", message)
    }

    public static func recentDebugLog() -> [String] {
        AppGroup.sharedDefaults.stringArray(forKey: debugLogKey) ?? []
    }

    // MARK: - Extension 写入

    @discardableResult
    public static func enqueueText(
        _ text: String,
        hostAppName: String?,
        title: String? = nil,
        userThought: String? = nil,
        audioFileURL: URL? = nil,
        wantsVoiceCapture: Bool = false
    ) throws -> UUID {
        let audioPath = try moveAudioIntoInboxIfNeeded(audioFileURL)
        let deferVoice = wantsVoiceCapture && audioPath == nil
        let item = ShareInboxItem(
            kind: .text,
            text: text,
            audioRelativePath: audioPath,
            hostAppName: hostAppName,
            title: normalized(title),
            userThought: normalized(userThought),
            wantsVoiceCapture: deferVoice
        )
        try append(item)
        appendDebug("enqueue text id=\(item.id) audio=\(audioPath ?? "nil") deferVoice=\(deferVoice)")
        return item.id
    }

    @discardableResult
    public static func enqueueImageData(
        _ data: Data,
        fileExtension: String = "jpg",
        hostAppName: String?,
        title: String? = nil,
        userThought: String? = nil,
        audioFileURL: URL? = nil,
        wantsVoiceCapture: Bool = false
    ) throws -> UUID {
        guard let dir = AppGroup.inboxDirectory else {
            appendDebug("enqueue image FAILED: no App Group container")
            throw InboxError.noAppGroup
        }
        let name = "shot-\(timestamp()).\(fileExtension)"
        let url = dir.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)

        let audioPath = try moveAudioIntoInboxIfNeeded(audioFileURL)
        let deferVoice = wantsVoiceCapture && audioPath == nil
        let item = ShareInboxItem(
            kind: .image,
            imageRelativePath: "ShareInbox/\(name)",
            audioRelativePath: audioPath,
            hostAppName: hostAppName,
            title: normalized(title),
            userThought: normalized(userThought),
            wantsVoiceCapture: deferVoice
        )
        try append(item)
        appendDebug("enqueue image id=\(item.id) audio=\(audioPath ?? "nil") deferVoice=\(deferVoice)")
        return item.id
    }

    /// 把扩展临时目录里的 m4a 挪进 App Group ShareInbox，返回相对路径
    public static func moveAudioIntoInboxIfNeeded(_ fileURL: URL?) throws -> String? {
        guard let fileURL else { return nil }
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            appendDebug("audio missing at \(fileURL.path)")
            return nil
        }
        guard let dir = AppGroup.inboxDirectory else { throw InboxError.noAppGroup }

        // 已在 App Group 内则直接用
        if let container = AppGroup.containerURL?.standardizedFileURL.path,
           fileURL.standardizedFileURL.path.hasPrefix(container) {
            let relative = String(fileURL.standardizedFileURL.path.dropFirst(container.count))
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return relative
        }

        let name = "voice-\(timestamp()).m4a"
        let dest = dir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.copyItem(at: fileURL, to: dest)
        try? FileManager.default.removeItem(at: fileURL)
        return "ShareInbox/\(name)"
    }

    // MARK: - 主 App 消费

    /// 取出并清空整队（含带 audio 的项）
    public static func takeAll() -> [ShareInboxItem] {
        let all = load()
        save([])
        return all
    }

    public static func remove(id: UUID) {
        save(load().filter { $0.id != id })
        appendDebug("remove id=\(id)")
    }

    // MARK: - Private

    private static func append(_ item: ShareInboxItem) throws {
        var items = load()
        items.append(item)
        save(items)
    }

    private static func save(_ items: [ShareInboxItem]) {
        if items.isEmpty {
            AppGroup.sharedDefaults.removeObject(forKey: queueKey)
        } else if let data = try? JSONEncoder().encode(items) {
            AppGroup.sharedDefaults.set(data, forKey: queueKey)
        }
        AppGroup.sharedDefaults.synchronize()
    }

    private static func load() -> [ShareInboxItem] {
        guard let data = AppGroup.sharedDefaults.data(forKey: queueKey) else { return [] }
        return (try? JSONDecoder().decode([ShareInboxItem].self, from: data)) ?? []
    }

    private static func normalized(_ thought: String?) -> String? {
        let t = thought?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return t.isEmpty ? nil : t
    }

    private static func timestamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        return f.string(from: Date())
    }

    public enum InboxError: Error {
        case noAppGroup
    }
}
