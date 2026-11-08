import Foundation

public enum AppGroup {
    public static let suiteName = "group.chunzhi-zhang.ReadSnap"

    public static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: suiteName)
    }

    public static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: suiteName) ?? .standard
    }

    /// 暂存区：Extension 写入的原图
    public static var inboxDirectory: URL? {
        guard let base = containerURL else { return nil }
        let dir = base.appendingPathComponent("ShareInbox", isDirectory: true)
        ensureDirectory(dir)
        return dir
    }

    /// 长期图片目录：主 App OCR 入库后使用
    public static var imagesDirectory: URL? {
        guard let base = containerURL else { return nil }
        let dir = base.appendingPathComponent("Images", isDirectory: true)
        ensureDirectory(dir)
        return dir
    }

    public static func absoluteURL(forRelativePath path: String) -> URL? {
        containerURL?.appendingPathComponent(path)
    }

    private static func ensureDirectory(_ url: URL) {
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }
}
