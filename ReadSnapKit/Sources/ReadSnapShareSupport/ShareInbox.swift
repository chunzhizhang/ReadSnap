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
    public let hostAppName: String?
    /// 面板选填说明 → title
    public let title: String?
    public let userThought: String?
    /// 图片分享 `suggestedName` 清洗后的自动标签（无 #）
    public let suggestedTag: String?

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        kind: Kind,
        text: String? = nil,
        imageRelativePath: String? = nil,
        hostAppName: String? = nil,
        title: String? = nil,
        userThought: String? = nil,
        suggestedTag: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.kind = kind
        self.text = text
        self.imageRelativePath = imageRelativePath
        self.hostAppName = hostAppName
        self.title = title
        self.userThought = userThought
        self.suggestedTag = suggestedTag
    }

    enum CodingKeys: String, CodingKey {
        case id, createdAt, kind, text, imageRelativePath
        case hostAppName, title, userThought, suggestedTag
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        kind = try c.decode(Kind.self, forKey: .kind)
        text = try c.decodeIfPresent(String.self, forKey: .text)
        imageRelativePath = try c.decodeIfPresent(String.self, forKey: .imageRelativePath)
        hostAppName = try c.decodeIfPresent(String.self, forKey: .hostAppName)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        userThought = try c.decodeIfPresent(String.self, forKey: .userThought)
        suggestedTag = try c.decodeIfPresent(String.self, forKey: .suggestedTag)
    }
}

public enum ShareInbox {
    public static let queueKey = "pendingShareInboxItems"
    public static let debugLogKey = "shareExtensionDebugLog"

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
        userThought: String? = nil
    ) throws -> UUID {
        let item = ShareInboxItem(
            kind: .text,
            text: text,
            hostAppName: hostAppName,
            title: normalized(title),
            userThought: normalized(userThought)
        )
        try append(item)
        appendDebug("enqueue text id=\(item.id)")
        return item.id
    }

    @discardableResult
    public static func enqueueImageData(
        _ data: Data,
        fileExtension: String = "jpg",
        hostAppName: String?,
        title: String? = nil,
        userThought: String? = nil,
        suggestedTag: String? = nil
    ) throws -> UUID {
        guard let dir = AppGroup.inboxDirectory else {
            appendDebug("enqueue image FAILED: no App Group container")
            throw InboxError.noAppGroup
        }
        let name = "shot-\(timestamp()).\(fileExtension)"
        let url = dir.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)

        let item = ShareInboxItem(
            kind: .image,
            imageRelativePath: "ShareInbox/\(name)",
            hostAppName: hostAppName,
            title: normalized(title),
            userThought: normalized(userThought),
            suggestedTag: normalized(suggestedTag)
        )
        try append(item)
        appendDebug("enqueue image id=\(item.id) tag=\(item.suggestedTag ?? "nil")")
        return item.id
    }

    // MARK: - 主 App 消费

    /// 取出并清空整队
    public static func takeAll() -> [ShareInboxItem] {
        let items = load()
        AppGroup.sharedDefaults.removeObject(forKey: queueKey)
        AppGroup.sharedDefaults.synchronize()
        if !items.isEmpty {
            appendDebug("takeAll count=\(items.count)")
        }
        return items
    }

    /// 把未消费完的条目放回队首（免费版条数门控时保留分享内容）
    public static func requeue(_ items: [ShareInboxItem]) {
        guard !items.isEmpty else { return }
        var existing = load()
        existing.insert(contentsOf: items, at: 0)
        if let data = try? JSONEncoder().encode(existing) {
            AppGroup.sharedDefaults.set(data, forKey: queueKey)
            AppGroup.sharedDefaults.synchronize()
            appendDebug("requeue count=\(items.count)")
        }
    }

    // MARK: - Private

    private static func append(_ item: ShareInboxItem) throws {
        var items = load()
        items.append(item)
        let data = try JSONEncoder().encode(items)
        AppGroup.sharedDefaults.set(data, forKey: queueKey)
        AppGroup.sharedDefaults.synchronize()
    }

    private static func load() -> [ShareInboxItem] {
        guard let data = AppGroup.sharedDefaults.data(forKey: queueKey) else { return [] }
        return (try? JSONDecoder().decode([ShareInboxItem].self, from: data)) ?? []
    }

    private static func normalized(_ value: String?) -> String? {
        guard let value else { return nil }
        let t = value.trimmingCharacters(in: .whitespacesAndNewlines)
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
