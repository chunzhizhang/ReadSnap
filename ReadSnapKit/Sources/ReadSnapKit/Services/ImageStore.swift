import Foundation
import UIKit
import ReadSnapShareSupport

public enum ImageStore {
    /// 主 App 侧保存处理后的图片（可压缩）
    public static func save(_ image: UIImage, quality: CGFloat = 0.9) throws -> String {
        guard let dir = AppGroup.imagesDirectory else {
            throw StoreError.noAppGroup
        }
        let name = "screenshot-\(filenameTimestamp()).jpg"
        let url = dir.appendingPathComponent(name)
        guard let data = image.jpegData(compressionQuality: quality) else {
            throw StoreError.encodeFailed
        }
        try data.write(to: url, options: .atomic)
        return "Images/\(name)"
    }

    /// 将 Inbox 暂存文件移动到 Images 永久目录，返回新相对路径
    public static func promoteFromInbox(relativePath: String) throws -> String {
        guard let src = AppGroup.absoluteURL(forRelativePath: relativePath),
              let dir = AppGroup.imagesDirectory else {
            throw StoreError.noAppGroup
        }
        let ext = src.pathExtension.isEmpty ? "jpg" : src.pathExtension
        let name = "screenshot-\(filenameTimestamp()).\(ext)"
        let dest = dir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.moveItem(at: src, to: dest)
        return "Images/\(name)"
    }

    /// 将 Inbox 暂存 m4a 移动到 Audio 永久目录
    public static func promoteAudioFromInbox(relativePath: String) throws -> String {
        guard let src = AppGroup.absoluteURL(forRelativePath: relativePath),
              let dir = AppGroup.audioDirectory else {
            throw StoreError.noAppGroup
        }
        let ext = src.pathExtension.isEmpty ? "m4a" : src.pathExtension
        let name = "voice-\(filenameTimestamp()).\(ext)"
        let dest = dir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.moveItem(at: src, to: dest)
        return "Audio/\(name)"
    }

    public static func load(relativePath: String) -> UIImage? {
        guard let url = AppGroup.absoluteURL(forRelativePath: relativePath) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    public enum StoreError: Error {
        case noAppGroup
        case encodeFailed
        case missingFile
    }

    private static func filenameTimestamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        return f.string(from: Date())
    }
}
