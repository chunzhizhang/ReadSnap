import Foundation

/// v7.0：仅用于「纯文字新建」——首行作标题，原文从第二行起存。
public enum DerivedTitle {
    public struct ComposeSplit: Equatable, Sendable {
        public let title: String?
        /// 第二行起的正文；仅有一行时为 nil（避免标题与原文重复）
        public let sourceText: String?

        public init(title: String?, sourceText: String?) {
            self.title = title
            self.sourceText = sourceText
        }
    }

    /// 纯文字新建入库：首行 → title（≤30 字加 …），其余 → sourceText
    public static func splitCompose(_ raw: String) -> ComposeSplit {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return ComposeSplit(title: nil, sourceText: nil) }

        let titleRaw: String
        let bodyRaw: String?
        if let nl = text.firstIndex(of: "\n") {
            titleRaw = String(text[..<nl]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rest = String(text[text.index(after: nl)...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            bodyRaw = rest.isEmpty ? nil : rest
        } else {
            titleRaw = text
            bodyRaw = nil
        }

        guard !titleRaw.isEmpty else {
            return ComposeSplit(title: nil, sourceText: bodyRaw)
        }
        let title = titleRaw.count > 30 ? String(titleRaw.prefix(30)) + "…" : titleRaw
        return ComposeSplit(title: title, sourceText: bodyRaw)
    }

    /// 预览用：仅取将入库的标题
    public static func fromBody(_ raw: String) -> String? {
        splitCompose(raw).title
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
