import Foundation

/// §4「一框两用 + 智能切分」
public enum SmartSplit {
    public struct Result: Equatable, Sendable {
        public let title: String?
        public let thought: String?

        public var previewLine: String {
            let t = title.map { String(localized: "标题：\($0)", bundle: .main) }
                ?? String(localized: "标题：—", bundle: .main)
            let th = thought.map { String(localized: "想法：\($0)", bundle: .main) }
                ?? String(localized: "想法：—", bundle: .main)
            return "\(t) · \(th)"
        }
    }

    public static func split(_ raw: String) -> Result {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            return Result(title: nil, thought: nil)
        }

        // 规则 A：含回车 → 首行 title，其余 thought
        if let nl = text.firstIndex(of: "\n") {
            let title = String(text[..<nl]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rest = String(text[text.index(after: nl)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return Result(
                title: title.isEmpty ? nil : clampTitle(title),
                thought: rest.isEmpty ? nil : rest
            )
        }

        // 规则 B：≤15 字 → 全部 title
        if text.count <= 15 {
            return Result(title: text, thought: nil)
        }

        // 规则 C：找第一个句末标点
        let terminals: Set<Character> = ["。", "！", "？", "!", "?"]
        if let idx = text.firstIndex(where: { terminals.contains($0) }) {
            let end = text.index(after: idx)
            let title = String(text[..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rest = String(text[end...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return Result(
                title: title.isEmpty ? nil : clampTitle(title),
                thought: rest.isEmpty ? nil : rest
            )
        }

        // 无标点：强制截前 15 字为 title
        let title = String(text.prefix(15))
        let rest = String(text.dropFirst(15)).trimmingCharacters(in: .whitespacesAndNewlines)
        return Result(title: title, thought: rest.isEmpty ? nil : rest)
    }

    private static func clampTitle(_ s: String) -> String {
        s.count <= 15 ? s : String(s.prefix(15))
    }
}
