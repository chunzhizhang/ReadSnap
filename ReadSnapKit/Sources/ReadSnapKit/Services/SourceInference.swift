import Foundation
import ReadSnapShareSupport

public struct InferredSource: Equatable {
    public var bookTitle: String?
    public var sourceName: String
    public var kind: Kind

    public enum Kind: String {
        case screenshot
        case text
        case jot
    }

    public init(bookTitle: String? = nil, sourceName: String, kind: Kind) {
        self.bookTitle = bookTitle
        self.sourceName = sourceName
        self.kind = kind
    }

    public var headerLabel: String {
        switch kind {
        case .screenshot:
            String(localized: "来自 \(sourceName) 的截图", bundle: .main)
        case .text:
            String(localized: "来自 \(sourceName) 的选中文本", bundle: .main)
        case .jot:
            String(localized: "随手记一笔", bundle: .main)
        }
    }

    /// 入库 tags：仅书名；来源走 Note.source，展示时再拼「来自」
    public var tags: [String] {
        var result: [String] = []
        if let book = bookTitle, !book.isEmpty {
            result.append(book.hasPrefix("《") ? book : "《\(book)》")
        }
        return result
    }
}

public enum SourceInference {
    /// 根据宿主 bundle / 文案粗略推断来源与书名
    public static func infer(
        hostBundleID: String?,
        hostAppName: String?,
        textSample: String?,
        isImage: Bool
    ) -> InferredSource {
        let source = resolveSourceName(bundleID: hostBundleID, appName: hostAppName, isImage: isImage)
        let book = ShareTagInference.guessBookTitle(from: textSample)
        return InferredSource(
            bookTitle: book,
            sourceName: source,
            kind: isImage ? .screenshot : .text
        )
    }

    private static func resolveSourceName(bundleID: String?, appName: String?, isImage: Bool) -> String {
        let id = (bundleID ?? "").lowercased()
        if id.contains("weread") { return "微信读书" }
        if id.contains("fanqie") || id.contains("dragonread") { return "番茄小说" }
        if id.contains("apple.mobilenotes") { return "备忘录" }
        if id.contains("safari") { return "Safari" }
        return ShareTagInference.resolveSourceName(hostAppName: appName, isImage: isImage)
    }
}
