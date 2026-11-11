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

    // MARK: - suggestedName → 自动标签

    /// 从图片 `NSItemProvider.suggestedName` 得到可入库标签；清洗失败则 nil（展示端退回来源 chip）
    public static func tagFromSuggestedName(_ raw: String?) -> String? {
        guard let cleaned = cleanSuggestedName(raw) else { return nil }
        let clamped = clampTagLength(cleaned)
        return clamped.isEmpty ? nil : clamped
    }

    /// 去掉常见网站 / 浏览器后缀与图片扩展名
    public static func cleanSuggestedName(_ raw: String?) -> String? {
        guard var text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }

        // 去掉路径残留，只留最后一段文件名
        if let slash = text.lastIndex(of: "/") {
            text = String(text[text.index(after: slash)...])
        }
        if let slash = text.lastIndex(of: "\\") {
            text = String(text[text.index(after: slash)...])
        }

        // 反复剥后缀，直到不再变化
        var previous = ""
        while previous != text {
            previous = text
            for pattern in suggestedNameSuffixPatterns {
                if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                   let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                   let range = Range(match.range, in: text) {
                    text.removeSubrange(range)
                }
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            // 收尾多余分隔符
            while let last = text.last, "-–—|·•_.".contains(last) {
                text.removeLast()
                text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        return text.isEmpty ? nil : text
    }

    /// 中文（含日韩）≤15 字；纯西文 ≤30 字符
    public static func clampTagLength(_ text: String) -> String {
        let limit = text.contains(where: \.isCJKRelated) ? 15 : 30
        guard text.count > limit else { return text }
        return String(text.prefix(limit))
    }

    /// 面板/列表展示用标签文案（已含 #），最多 3 个
    public static func displayChipLabels(
        bookTitle: String?,
        sourceName: String,
        isImage: Bool
    ) -> [String] {
        var chips: [String] = []
        if let book = bookTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !book.isEmpty {
            chips.append("#\(book)")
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

    /// 常见站点 / 浏览器尾缀（大小写不敏感）
    private static let suggestedNameSuffixPatterns: [String] = [
        #"\s*[-–—|·•:：]\s*Project Gutenberg\s*$"#,
        #"(?i)\s+Project Gutenberg\s*$"#,
        #"\s*[-–—|·•:：]\s*Wikipedia\s*$"#,
        #"(?i)\s+Wikipedia\s*$"#,
        #"\s*[-–—|·•:：]\s*Safari\s*$"#,
        #"(?i)\s+Safari\s*$"#,
        #"\s*[-–—|·•:：]\s*Chrome\s*$"#,
        #"\s*[-–—|·•:：]\s*Firefox\s*$"#,
        #"\s*[-–—|·•:：]\s*Edge\s*$"#,
        #"\s*[-–—|·•:：]\s*Google\s*$"#,
        #"\s*[-–—|·•:：]\s*Bing\s*$"#,
        #"\s*[-–—|·•:：]\s*微信\s*$"#,
        #"\s*[-–—|·•:：]\s*WeChat\s*$"#,
        #"\s*[-–—|·•:：]\s*微博\s*$"#,
        #"\s*[-–—|·•:：]\s*知乎\s*$"#,
        #"(?i)\.(png|jpe?g|heic|gif|webp|bmp|tiff?)$"#,
    ]
}

private extension Character {
    /// 汉字 / 假名 / 韩文 → 走 15 字上限
    var isCJKRelated: Bool {
        unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x4E00...0x9FFF, // CJK Unified
                 0x3400...0x4DBF, // CJK Ext A
                 0xF900...0xFAFF, // CJK Compatibility
                 0x3040...0x30FF, // Hiragana + Katakana
                 0xAC00...0xD7AF: // Hangul
                return true
            default:
                return false
            }
        }
    }
}
