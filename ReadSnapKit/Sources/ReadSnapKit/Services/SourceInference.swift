import Foundation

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
        let book = guessBookTitle(from: textSample)
        return InferredSource(
            bookTitle: book,
            sourceName: source,
            kind: isImage ? .screenshot : .text
        )
    }

    private static func resolveSourceName(bundleID: String?, appName: String?, isImage: Bool) -> String {
        let id = (bundleID ?? "").lowercased()
        let name = (appName ?? "").lowercased()

        // 入库稳定中文哨兵；展示时再经 L10n.displayTag 本地化
        if id.contains("weread") || name.contains("微信读书") { return "微信读书" }
        if id.contains("fanqie") || id.contains("dragonread") || name.contains("番茄") { return "番茄小说" }
        if id.contains("apple.mobilenotes") || name.contains("备忘录") { return "备忘录" }
        if id.contains("safari") || name.contains("safari") { return "Safari" }
        if !name.isEmpty { return appName! }
        return isImage ? "截图" : "选中文本"
    }

    private static func guessBookTitle(from text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        // 《书名》
        if let regex = try? NSRegularExpression(pattern: "《([^》]{1,20})》"),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let range = Range(match.range(at: 1), in: text) {
            return "《\(text[range])》"
        }
        return nil
    }
}
