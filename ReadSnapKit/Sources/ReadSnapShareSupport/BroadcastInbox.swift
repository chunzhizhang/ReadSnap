import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Broadcast 扩展 → 主 App 的长图回传通道（App Group）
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

    /// 扩展写入 PNG，并标记待消费
    @discardableResult
    public static func publishPNG(_ image: CGImage) throws -> String {
        guard let dir = directory else {
            throw CocoaError(.fileNoSuchFile)
        }
        let name = "live-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(8)).png"
        let url = dir.appendingPathComponent(name)
        try writePNG(image, to: url)

        let relative = "BroadcastInbox/\(name)"
        let defaults = AppGroup.sharedDefaults
        defaults.set(relative, forKey: pendingPathKey)
        defaults.set(Date().timeIntervalSince1970, forKey: pendingAtKey)
        defaults.set(image.width, forKey: pendingWidthKey)
        defaults.set(image.height, forKey: pendingHeightKey)
        defaults.removeObject(forKey: lastErrorKey)
        defaults.synchronize()

        // 轻量通知主 App（若在前台）
        notifyMainApp()
        return relative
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

    /// 主 App 展示后清除标记（文件可保留给结果页使用）
    public static func clearPendingMarker() {
        let defaults = AppGroup.sharedDefaults
        defaults.removeObject(forKey: pendingPathKey)
        defaults.removeObject(forKey: pendingAtKey)
        defaults.removeObject(forKey: pendingWidthKey)
        defaults.removeObject(forKey: pendingHeightKey)
        defaults.synchronize()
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
