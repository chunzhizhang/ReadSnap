import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Broadcast 扩展 → 主 App 的回传通道（App Group）
///
/// 现主路径：扩展 `LiveStitchSession` 边录边拼 → `publishPNG`，主 App 直接附件化。
/// 开录时可清掉实验期关键帧目录 / MP4；待消费的 PNG 不会在消费前被误删。
public enum BroadcastInbox {
    public static let extensionBundleID = "chunzhi-zhang.ReadSnap.BroadcastUpload"

    private static let pendingPathKey = "broadcast.pendingRelativePath"
    private static let pendingAtKey = "broadcast.pendingAt"
    private static let pendingWidthKey = "broadcast.pendingWidth"
    private static let pendingHeightKey = "broadcast.pendingHeight"
    public static let lastErrorKey = "broadcast.lastError"

    public static var directory: URL? {
        guard let base = AppGroup.containerURL else { return nil }
        let dir = base.appendingPathComponent("BroadcastInbox", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// 扩展写入关键帧目录（含 manifest.json），并标记待消费
    @discardableResult
    public static func publishFrameSession(directoryURL: URL, frameCount: Int) throws -> String {
        guard let dir = directory else {
            throw CocoaError(.fileNoSuchFile)
        }
        let name: String
        if directoryURL.deletingLastPathComponent().standardizedFileURL == dir.standardizedFileURL {
            name = directoryURL.lastPathComponent
        } else {
            name = "live-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(8)).frames"
            let dest = dir.appendingPathComponent(name, isDirectory: true)
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.moveItem(at: directoryURL, to: dest)
        }
        let absolute = dir.appendingPathComponent(name, isDirectory: true)
        guard FileManager.default.fileExists(atPath: absolute.path) else {
            throw CocoaError(.fileNoSuchFile)
        }

        let relative = "BroadcastInbox/\(name)"
        markPending(relativePath: relative, width: max(0, frameCount), height: 0)
        notifyMainApp()
        return relative
    }

    /// 扩展写入已完成的 MP4（旧试验路径，保留接口）
    @discardableResult
    public static func publishMovie(fileURL: URL, frameCount: Int = 0) throws -> String {
        guard let dir = directory else {
            throw CocoaError(.fileNoSuchFile)
        }
        let name: String
        if fileURL.deletingLastPathComponent().standardizedFileURL == dir.standardizedFileURL {
            name = fileURL.lastPathComponent
        } else {
            name = "live-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(8)).mp4"
            let dest = dir.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.moveItem(at: fileURL, to: dest)
        }
        guard FileManager.default.fileExists(atPath: dir.appendingPathComponent(name).path) else {
            throw CocoaError(.fileNoSuchFile)
        }

        let relative = "BroadcastInbox/\(name)"
        markPending(relativePath: relative, width: max(0, frameCount), height: 0)
        notifyMainApp()
        return relative
    }

    /// 扩展写入已拼好的长图 PNG（当前主路径）
    @discardableResult
    public static func publishPNG(_ image: CGImage) throws -> String {
        guard let dir = directory else {
            throw CocoaError(.fileNoSuchFile)
        }
        let name = "live-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(8)).png"
        let url = dir.appendingPathComponent(name)
        try writePNG(image, to: url)

        let relative = "BroadcastInbox/\(name)"
        markPending(relativePath: relative, width: image.width, height: image.height)
        notifyMainApp()
        return relative
    }

    private static func markPending(relativePath: String, width: Int, height: Int) {
        let defaults = AppGroup.sharedDefaults
        defaults.set(relativePath, forKey: pendingPathKey)
        defaults.set(Date().timeIntervalSince1970, forKey: pendingAtKey)
        defaults.set(width, forKey: pendingWidthKey)
        defaults.set(height, forKey: pendingHeightKey)
        defaults.removeObject(forKey: lastErrorKey)
        defaults.synchronize()
    }

    public static func lastErrorMessage() -> String? {
        AppGroup.sharedDefaults.string(forKey: lastErrorKey)
    }

    public static func clearLastError() {
        let defaults = AppGroup.sharedDefaults
        defaults.removeObject(forKey: lastErrorKey)
        defaults.synchronize()
    }

    public struct Pending: Sendable {
        public let relativePath: String
        public let absoluteURL: URL
        public let width: Int
        public let height: Int
        public let createdAt: Date

        public var isFrameSession: Bool {
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: absoluteURL.path, isDirectory: &isDir),
                  isDir.boolValue
            else { return false }
            return FileManager.default.fileExists(
                atPath: absoluteURL.appendingPathComponent("manifest.json").path
            )
        }

        public var isMovie: Bool {
            let ext = absoluteURL.pathExtension.lowercased()
            return ext == "mp4" || ext == "mov" || ext == "m4v"
        }
    }

    /// 主 App 读取待展示结果（不消费）
    public static func peekPending() -> Pending? {
        let defaults = AppGroup.sharedDefaults
        guard let relative = defaults.string(forKey: pendingPathKey),
              let url = AppGroup.absoluteURL(forRelativePath: relative),
              FileManager.default.fileExists(atPath: url.path)
        else { return nil }
        let at = defaults.double(forKey: pendingAtKey)
        return Pending(
            relativePath: relative,
            absoluteURL: url,
            width: defaults.integer(forKey: pendingWidthKey),
            height: defaults.integer(forKey: pendingHeightKey),
            createdAt: Date(timeIntervalSince1970: at > 0 ? at : Date().timeIntervalSince1970)
        )
    }

    /// 读取关键帧目录中的有序图片 URL
    public static func frameURLs(inSessionDirectory dir: URL) throws -> [URL] {
        let manifestURL = dir.appendingPathComponent("manifest.json")
        if let data = try? Data(contentsOf: manifestURL),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let names = obj["frames"] as? [String],
           !names.isEmpty
        {
            return names.map { dir.appendingPathComponent($0) }
        }
        let files = try FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        return files
            .filter { $0.pathExtension.lowercased() == "jpg" || $0.pathExtension.lowercased() == "jpeg" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    public static func clearPendingMarker() {
        let defaults = AppGroup.sharedDefaults
        defaults.removeObject(forKey: pendingPathKey)
        defaults.removeObject(forKey: pendingAtKey)
        defaults.removeObject(forKey: pendingWidthKey)
        defaults.removeObject(forKey: pendingHeightKey)
        defaults.synchronize()
    }

    /// 清掉实验期关键帧目录 / MP4；PNG 仅在非「当前 pending」时删除，避免消费前误删待导入长图
    public static func purgeObsoleteArtifacts() {
        guard let dir = directory else { return }
        let fm = FileManager.default
        let pendingPath = peekPending()?.absoluteURL.path
        guard let items = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        for url in items {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                // 旧 JPEG 关键帧会话
                try? fm.removeItem(at: url)
                continue
            }
            let ext = url.pathExtension.lowercased()
            if ext == "mp4" || ext == "mov" || ext == "m4v" {
                try? fm.removeItem(at: url)
            } else if ext == "png", url.path != pendingPath {
                try? fm.removeItem(at: url)
            }
        }
    }

    public static let darwinNotificationName = "chunzhi-zhang.ReadSnap.broadcastFinished" as CFString

    private static func notifyMainApp() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(rawValue: darwinNotificationName),
            nil,
            nil,
            true
        )
    }

    private static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let dest = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw CocoaError(.fileWriteUnknown)
        }
    }
}
