import Foundation

public enum AppGroup {
    /// 主 App 与 Share Extension 共享容器
    public static let suiteName = "group.chunzhi-zhang.shiguang"

    public static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: suiteName)
    }

    public static var imagesDirectory: URL? {
        guard let base = containerURL else { return nil }
        let dir = base.appendingPathComponent("Images", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// 将相对路径解析为 App Group 内绝对 URL
    public static func absoluteURL(forRelativePath path: String) -> URL? {
        containerURL?.appendingPathComponent(path)
    }
}
