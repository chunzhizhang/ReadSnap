import Foundation

public extension String {
    /// Vision OCR 原文清洗：去网文 UI 噪音 → 合并软折行 → 压缩空行。
    /// 清洗结果应写入 `Note.sourceText`。
    func cleanOCRText() -> String {
        // 1) 统一换行
        let normalized = replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        // 2) 按行过滤无意义内容（第X章、得X金币、时间条等）
        let rawLines = normalized.components(separatedBy: "\n")
        let kept: [String] = rawLines.compactMap { line in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            let stripped = Self.stripInlineNoise(trimmed)
            guard !stripped.isEmpty else { return nil }
            guard !Self.isJunkOCRLine(stripped) else { return nil }
            return stripped
        }

        // 3) 未以句末标点结尾的折行合并（去掉中间的 \n）
        var paragraphs: [String] = []
        var current = ""
        for line in kept {
            if current.isEmpty {
                current = line
                continue
            }
            if Self.endsWithSentenceTerminator(current) {
                paragraphs.append(current)
                current = line
            } else {
                // 软折行：中文直接粘；英文词间补空格（含行末连字符折行）
                current = Self.joinSoftWrapped(current, line)
            }
        }
        if !current.isEmpty {
            paragraphs.append(current)
        }

        // 4) 段落之间单换行；再压掉连续空行
        var text = paragraphs.joined(separator: "\n")
        if let regex = try? NSRegularExpression(pattern: #"\n{2,}"#) {
            let range = NSRange(text.startIndex..., in: text)
            text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "\n")
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 是否仍像未清洗的网文 OCR（用于打开旧笔记时补洗）
    var looksLikeDirtyOCR: Bool {
        if contains("金币") { return true }
        if range(of: #"第\s*\d+\s*章"#, options: .regularExpression) != nil { return true }
        if range(of: #"得\s*\d+\s*金币"#, options: .regularExpression) != nil { return true }
        if contains("\n\n\n") { return true }
        // 句末粘着气泡误读：。回 / ！同
        if range(of: #"[。！？!?…」』""]\s*[回同口曰DdO〇]{1,2}(?=\s|$)"#, options: .regularExpression) != nil {
            return true
        }
        // 行末单独数字气泡
        if range(of: #"[\u4e00-\u9fff。！？]\s*\d{1,3}\s*$"#, options: .regularExpression) != nil {
            return true
        }
        // 大量短行、很少句末标点 → 多半是软折行未合并
        let lines = components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if lines.count >= 6 {
            let terminated = lines.filter { Self.endsWithSentenceTerminator($0) }.count
            if terminated * 3 < lines.count { return true }
        }
        return false
    }

    // MARK: - Helpers

    private static let sentenceTerminators: Set<Character> = [
        "。", "！", "？", "!", "?", "…", "」", "』", "”", "\"",
    ]

    private static func endsWithSentenceTerminator(_ s: String) -> Bool {
        guard let last = s.trimmingCharacters(in: .whitespacesAndNewlines).last else { return false }
        return sentenceTerminators.contains(last)
    }

    /// 合并 OCR 软折行：`My`+`feelings` → `My feelings`；中文仍无空格粘连。
    private static func joinSoftWrapped(_ left: String, _ right: String) -> String {
        // 英文行末连字符折行：feel- + ings → feelings
        if let last = left.last, Self.lineEndHyphens.contains(last),
           left.count >= 2,
           left.dropLast().last?.isLetter == true,
           right.first?.isLetter == true {
            return String(left.dropLast()) + right
        }

        if let a = left.last, let b = right.first, needsInterWordSpace(a, b) {
            return left + " " + right
        }
        return left + right
    }

    private static let lineEndHyphens: Set<Character> = ["-", "‐", "‑", "‒"]

    private static func needsInterWordSpace(_ a: Character, _ b: Character) -> Bool {
        if isLatinTokenChar(a), isLatinTokenChar(b) { return true }
        // `do.` + `My` → `do. My`（英文句号不在 sentenceTerminators 里，走软折行）
        let trailingPunct: Set<Character> = [
            ".", ",", ";", ":", "!", "?", ")", "]", "\"", "'", "\u{2019}", "\u{201D}",
        ]
        if trailingPunct.contains(a), isLatinTokenChar(b) || b.isNumber { return true }
        return false
    }

    private static func isLatinTokenChar(_ c: Character) -> Bool {
        c.isASCII && (c.isLetter || c.isNumber)
    }

    private static func isJunkOCRLine(_ s: String) -> Bool {
        // 第X章 / 章节标题行
        if s.range(of: #"第\s*\d+\s*章"#, options: .regularExpression) != nil { return true }
        // 得X金币 / 含金币的 UI 行
        if s.range(of: #"得\s*\d+\s*金币"#, options: .regularExpression) != nil { return true }
        if s.contains("金币") { return true }
        // 〈…〉 顶栏
        if s.contains("〈") || s.contains("〉") { return true }
        // 纯时间 / 时间+少量符号
        if s.range(of: #"^\d{1,2}:\d{2}$"#, options: .regularExpression) != nil { return true }
        if s.range(of: #"^\d{1,2}:\d{2}\s*.{0,4}$"#, options: .regularExpression) != nil { return true }
        // 阅读进度 1195/10894
        if s.range(of: #"^\d+\s*/\s*\d+$"#, options: .regularExpression) != nil { return true }
        // 单独成行的气泡数字 / 误读字（1、14、回、同…）
        if s.range(of: #"^\d{1,3}$"#, options: .regularExpression) != nil { return true }
        if isBubbleConfusableToken(s) { return true }
        // 过短噪音：无汉字且无拉丁字母（避免误删英文短行如 "My" / "I"）
        let han = s.unicodeScalars.filter { (0x4E00...0x9FFF).contains($0.value) }.count
        if han == 0, !s.contains(where: { $0.isASCII && $0.isLetter }), s.count <= 8 {
            return true
        }
        return false
    }

    private static func stripInlineNoise(_ s: String) -> String {
        var result = s
        let patterns = [
            #"\(\d+\s*$"#,
            #"\(\d+\)"#,
            #"[（(]\s*\d+\s*[)）]"#,
            #"[“\"]?[⑥⑦⑧⑨①②③④⑤⑩]\s*$"#,
            #"[（(][A-Za-z®]+[)）]?\s*$"#,
            // 行末气泡数字（识别正确时）
            #"(?<=[\u4e00-\u9fff。！？!?…」』""])\s*\d{1,3}$"#,
            // 句末粘着的气泡误读：。回 / ！同 / …D
            #"(?<=[。！？!?…」』""])\s*[回同口曰DdO〇]{1,2}$"#,
            // 无标点短句末尾粘一个误读气泡字（至少 2 个汉字在前，降低误伤「相同」等）
            #"(?<=[\u4e00-\u9fff]{2})[回口曰DdO〇]$"#,
            // 14→同：仅在「非“相/不/共/雷”」等常见搭配后、且行末单独一个「同」时剥掉仍偏猛；
            // 这里只剥「标点/数字后的同」，以及「刑/局/方」等网文高频收尾字后的同
            #"(?<=[刑局方卦象支])同$"#,
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "")
        }
        return result
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isBubbleConfusableToken(_ s: String) -> Bool {
        let confusables: Set<Character> = ["回", "同", "口", "曰", "D", "d", "O", "〇"]
        return s.count <= 2 && s.allSatisfy { confusables.contains($0) }
    }
}

/// 兼容旧调用点
public enum OCRTextCleaner {
    public static func clean(_ raw: String) -> String {
        raw.cleanOCRText()
    }

    public static func looksDirty(_ text: String) -> Bool {
        text.looksLikeDirtyOCR
    }
}
