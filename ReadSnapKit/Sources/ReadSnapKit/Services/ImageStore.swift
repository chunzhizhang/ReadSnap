import Foundation
import UIKit
import ImageIO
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

    /// 拼长图等无损产物（PNG）
    public static func savePNG(_ image: UIImage) throws -> String {
        guard let cg = image.cgImage else { throw StoreError.encodeFailed }
        return try savePNG(cg)
    }

    public static func savePNG(_ cgImage: CGImage) throws -> String {
        guard let dir = AppGroup.imagesDirectory else {
            throw StoreError.noAppGroup
        }
        let name = "stitch-\(filenameTimestamp()).png"
        let url = dir.appendingPathComponent(name)
        // 直接走 ImageIO，避免 UIImage.pngData 对超长图二次缓冲
        guard let dest = CGImageDestinationCreateWithURL(
            url as CFURL,
            "public.png" as CFString,
            1,
            nil
        ) else { throw StoreError.encodeFailed }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else { throw StoreError.encodeFailed }
        return "Images/\(name)"
    }

    /// 将 Inbox 暂存文件移动到 Images 永久目录，返回新相对路径
    public static func promoteFromInbox(relativePath: String) throws -> String {
        guard let src = AppGroup.absoluteURL(forRelativePath: relativePath) else {
            throw StoreError.missingFile
        }
        return try promoteFile(from: src, preferredPrefix: "screenshot")
    }

    /// 将 Broadcast / 任意 App Group 文件挪到 Images（避免大 PNG 解码再重编码卡住）
    public static func promoteFile(from src: URL, preferredPrefix: String = "stitch") throws -> String {
        guard let dir = AppGroup.imagesDirectory else {
            throw StoreError.noAppGroup
        }
        guard FileManager.default.fileExists(atPath: src.path) else {
            throw StoreError.missingFile
        }
        let ext = src.pathExtension.isEmpty ? "png" : src.pathExtension
        let name = "\(preferredPrefix)-\(filenameTimestamp()).\(ext)"
        let dest = dir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.moveItem(at: src, to: dest)
        return "Images/\(name)"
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
