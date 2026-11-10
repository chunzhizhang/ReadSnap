import Foundation
import SwiftData

@Model
public final class Note {
    public var id: UUID = UUID()
    public var createdAt: Date = Date()
    /// 自动生成或用户输入；纯图时可空
    public var title: String?
    /// 原文区：OCR 文本或选中文本；纯随手记时为用户输入的正文
    public var sourceText: String?
    /// 用户想法，一笔记可以有 0..n 条
    @Relationship(deleteRule: .cascade, inverse: \Thought.note)
    public var thoughts: [Thought] = []
    /// 截图本地相对路径；nil 表示纯文本笔记
    public var imagePath: String?
    /// 自动/手动标签（含书名等）
    public var tags: [String] = []
    /// 来源标识，如 "番茄小说" / "微信读书" / "随手记"
    public var source: String = ""

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        title: String? = nil,
        sourceText: String? = nil,
        thoughts: [Thought] = [],
        imagePath: String? = nil,
        tags: [String] = [],
        source: String = ""
    ) {
        self.id = id
        self.createdAt = createdAt
        self.title = title
        self.sourceText = sourceText
        self.thoughts = thoughts
        self.imagePath = imagePath
        self.tags = tags
        self.source = source
    }

    private static let genericTagNames: Set<String> = [
        "未命名", "未命名截图", "未命名摘录", "截图", "选中文本"
    ]

    public var bookTitle: String? {
        tags.first { !Self.genericTagNames.contains($0) }
    }

    public var isScreenshot: Bool {
        imagePath != nil
    }

    /// 无有效标题/OCR 的纯截图
    public var isPureImage: Bool {
        guard isScreenshot else { return false }
        let t = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let src = sourceText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return t.isEmpty && (src.isEmpty || src.hasPrefix("（未能"))
    }

    public var excerpt: String {
        sourceText ?? ""
    }

    public var sortedThoughts: [Thought] {
        thoughts.sorted { $0.createdAt < $1.createdAt }
    }

    /// 列表芯片：书名 / 来源 / 至多一个「截图」，去掉「未命名*」重复
    public var displayTags: [String] {
        var result: [String] = []
        for raw in tags {
            let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, !Self.genericTagNames.contains(t) else { continue }
            if !result.contains(t) { result.append(t) }
        }
        let src = source.trimmingCharacters(in: .whitespacesAndNewlines)
        if !src.isEmpty, !Self.genericTagNames.contains(src), !result.contains(src) {
            result.append(src)
        }
        if isScreenshot, !result.contains("截图") {
            if result.isEmpty || result.count < 3 {
                result.append("截图")
            }
        }
        return Array(result.prefix(3))
    }

    /// 用户明确写过的标题（详情页有则显示，无则跳过标题区）
    public var hasExplicitTitle: Bool {
        guard let title else { return false }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return !t.isEmpty && !Self.genericTagNames.contains(t)
    }

    /// 完整标题（不做字数截断；列表/详情用 lineLimit 控制展示）
    public var displayTitle: String {
        if hasExplicitTitle, let title {
            return title.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let latest = sortedThoughts.last?.text.trimmingCharacters(in: .whitespacesAndNewlines),
           !latest.isEmpty {
            return latest
        }
        if let src = sourceText?.trimmingCharacters(in: .whitespacesAndNewlines),
           !src.isEmpty, !src.hasPrefix("（未能") {
            return src
        }
        return ""
    }

    public var cardSummary: String {
        if let latest = sortedThoughts.last?.text.trimmingCharacters(in: .whitespacesAndNewlines),
           !latest.isEmpty {
            return latest
        }
        let src = sourceText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if src.hasPrefix("（未能") { return "" }
        return src
    }
}
