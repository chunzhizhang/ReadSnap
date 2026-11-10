import Foundation

/// v7.0：仅用于「纯文字新建」的派生标题。
/// 正文整段进 `sourceText`；标题取首行/首句（≤30 字，超出加 …），不产生想法、不改写正文。
public enum DerivedTitle {
    public static func fromBody(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        let firstLine: String
        if let nl = text.firstIndex(of: "\n") {
            firstLine = String(text[..<nl]).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            firstLine = text
        }
        guard !firstLine.isEmpty else { return nil }

        let terminals: Set<Character> = ["。", "！", "？", "!", "?", "."]
        var title = firstLine
        if let idx = firstLine.firstIndex(where: { terminals.contains($0) }) {
            title = String(firstLine[...idx])
            while let last = title.last, terminals.contains(last) || last.isWhitespace {
                title.removeLast()
            }
        }
        title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        if title.count > 30 {
            return String(title.prefix(30)) + "…"
        }
        return title
    }
}

/// 兼容旧调用名；语义已变为派生标题，不再切分想法
@available(*, deprecated, renamed: "DerivedTitle")
public enum SmartSplit {
    public struct Result: Equatable, Sendable {
        public let title: String?
        public let thought: String?
    }

    public static func split(_ raw: String) -> Result {
        Result(title: DerivedTitle.fromBody(raw), thought: nil)
    }
}
