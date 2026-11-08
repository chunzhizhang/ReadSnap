import Foundation

/// Extension → 主 App 的轻量中转载荷。只 Codable + 文件路径，不做 OCR / DB。
public struct ShareInboxItem: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case text
        case image
    }

    public let id: UUID
    public let createdAt: Date
    public let kind: Kind
    /// 纯文本正文；图片项可为 nil
    public let text: String?
    /// 相对 App Group 根的路径，如 `ShareInbox/xxx.jpg`
    public let imageRelativePath: String?
    public let hostAppName: String?

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        kind: Kind,
        text: String? = nil,
        imageRelativePath: String? = nil,
        hostAppName: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.kind = kind
        self.text = text
        self.imageRelativePath = imageRelativePath
        self.hostAppName = hostAppName
    }
}

public enum ShareInbox {
    public static let queueKey = "pendingShareInboxItems"

    // MARK: - Extension 写入（轻量）

    public static func enqueueText(_ text: String, hostAppName: String?) throws {
        let item = ShareInboxItem(
            kind: .text,
            text: text,
            hostAppName: hostAppName
        )
        try append(item)
    }

    /// 直接落盘原始 Data，不做 UIImage 解码 / 压缩
    public static func enqueueImageData(
        _ data: Data,
        fileExtension: String = "jpg",
        hostAppName: String?
    ) throws {
        guard let dir = AppGroup.inboxDirectory else {
            throw InboxError.noAppGroup
        }
        let name = "shot-\(timestamp()).\(fileExtension)"
        let url = dir.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)

        let item = ShareInboxItem(
            kind: .image,
            imageRelativePath: "ShareInbox/\(name)",
            hostAppName: hostAppName
        )
        try append(item)
    }

    // MARK: - 主 App 消费

    public static func peekAll() -> [ShareInboxItem] {
        load()
    }

    /// 取出并清空队列（原子：先读再写空）
    public static func takeAll() -> [ShareInboxItem] {
        let items = load()
        guard !items.isEmpty else { return [] }
        AppGroup.sharedDefaults.removeObject(forKey: queueKey)
        AppGroup.sharedDefaults.synchronize()
        return items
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
