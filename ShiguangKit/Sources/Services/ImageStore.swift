import Foundation
import UIKit

public enum ImageStore {
    /// 将图片写入 App Group，返回相对路径（存入 Note.imagePath）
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

    public static func load(relativePath: String) -> UIImage? {
        guard let url = AppGroup.absoluteURL(forRelativePath: relativePath) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    public enum StoreError: Error {
        case noAppGroup
        case encodeFailed
    }

    private static func filenameTimestamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        return f.string(from: Date())
    }
}
