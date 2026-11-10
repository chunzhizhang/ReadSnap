import Foundation

/// 「一框两用」：仅按回车分割，不做任何字数截断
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

        if let nl = text.firstIndex(of: "\n") {
            let title = String(text[..<nl]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rest = String(text[text.index(after: nl)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return Result(
                title: title.isEmpty ? nil : title,
                thought: rest.isEmpty ? nil : rest
            )
        }

        // 无回车：全文进 title，不截断、不挪到 thoughts
        return Result(title: text, thought: nil)
    }
}
