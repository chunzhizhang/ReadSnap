import Foundation

/// 扩展与主 App 共用的轻量标签推断（不跑 OCR / Vision）
public enum ShareTagInference {
    /// 从文案里抓《书名》
    public static func guessBookTitle(from text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        guard let regex = try? NSRegularExpression(pattern: "《([^》]{1,20})》"),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return "《\(text[range])》"
    }

    /// 宿主名 → 稳定入库来源名（中文哨兵）
    public static func resolveSourceName(hostAppName: String?, isImage: Bool) -> String {
        let name = (hostAppName ?? "").lowercased()
        if name.contains("微信读书") || name.contains("weread") { return "微信读书" }
        if name.contains("番茄") || name.contains("fanqie") || name.contains("dragonread") {
            return "番茄小说"
        }
        if name.contains("备忘录") || name.contains("notes") { return "备忘录" }
        if name.contains("safari") { return "Safari" }
        if let hostAppName, !hostAppName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return hostAppName.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return isImage ? "截图" : "选中文本"
    }

    /// 面板/列表展示用标签文案（已含 #），最多 3 个
    public static func displayChipLabels(
        bookTitle: String?,
        sourceName: String,
        isImage: Bool
    ) -> [String] {
        var chips: [String] = []
        if let book = bookTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !book.isEmpty {
            let normalized = book.hasPrefix("《") ? book : "《\(book)》"
            chips.append("#\(normalized)")
        }

        let src = sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        let generics: Set<String> = ["截图", "选中文本", "未命名", "未命名截图", "未命名摘录"]
        if !src.isEmpty, !generics.contains(src) {
            chips.append("# \(String(localized: "list.from \(src)"))")
        }

        if isImage, chips.count < 3 {
            chips.append("#\(String(localized: "截图"))")
        }
        return Array(chips.prefix(3))
    }
}
