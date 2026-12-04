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
    /// 截图本地相对路径（遗留单图字段；与 `images.first` 保持同步）
    public var imagePath: String?
    /// 图片附件相对路径（截图 / 照片 / 长图），存 App Group 容器
    public var images: [String] = []
    /// 自动/手动标签（含书名等）
    public var tags: [String] = []
    /// 来源标识，如 "番茄小说" / "微信读书" / "随手记"
    public var source: String = ""
    /// 内置引导教程；用户创建第一条真实笔记后会被删除
    public var isTutorial: Bool = false

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        title: String? = nil,
        sourceText: String? = nil,
        thoughts: [Thought] = [],
        imagePath: String? = nil,
        images: [String] = [],
        tags: [String] = [],
        source: String = "",
        isTutorial: Bool = false
    ) {
        self.id = id
        self.createdAt = createdAt
        self.title = title
        self.sourceText = sourceText
        self.thoughts = thoughts
        var merged = images
        if let imagePath, !imagePath.isEmpty, !merged.contains(imagePath) {
            merged.insert(imagePath, at: 0)
        }
        self.images = merged
        self.imagePath = merged.first
        self.tags = tags
        self.source = source
        self.isTutorial = isTutorial
    }

    /// 一次性：把遗留 `imagePath` 并入 `images`
    public static func migrateImagePaths(in context: ModelContext) {
        let descriptor = FetchDescriptor<Note>()
        guard let notes = try? context.fetch(descriptor) else { return }
        var changed = false
        for note in notes {
            if let path = note.imagePath, !path.isEmpty, !note.images.contains(path) {
                note.images.insert(path, at: 0)
                changed = true
            } else if note.imagePath == nil, let first = note.images.first {
                note.imagePath = first
                changed = true
            }
        }
        if changed { try? context.save() }
    }

    public func setImages(_ paths: [String]) {
        images = paths
        imagePath = paths.first
    }

    /// 用户保存了真实笔记后调用：清掉所有教程
    public static func dismissTutorials(in context: ModelContext) {
        let descriptor = FetchDescriptor<Note>(
            predicate: #Predicate { $0.isTutorial == true }
        )
        guard let tutorials = try? context.fetch(descriptor), !tutorials.isEmpty else { return }
        for note in tutorials {
            context.delete(note)
        }
        try? context.save()
    }

    private static let genericTagNames: Set<String> = [
        "未命名", "未命名截图", "未命名摘录", "截图", "选中文本"
    ]

    /// 删除/保存后列表可能短暂持有已脱离 context 的实例；此时读属性会 Fatal error。
    public var isBoundToContext: Bool { modelContext != nil }

    public var bookTitle: String? {
        guard isBoundToContext else { return nil }
        return tags.first { !Self.genericTagNames.contains($0) }
    }

    public var isScreenshot: Bool {
        guard isBoundToContext else { return false }
        return !images.isEmpty || imagePath != nil
    }

    /// 主展示图路径（多图时取第一张）
    public var primaryImagePath: String? {
        guard isBoundToContext else { return nil }
        return images.first ?? imagePath
    }

    /// 全部图片附件（优先 `images`；遗留单图走 `imagePath`）
    public var allImagePaths: [String] {
        guard isBoundToContext else { return [] }
        if !images.isEmpty { return images }
        if let imagePath, !imagePath.isEmpty { return [imagePath] }
        return []
    }

    /// 无有效标题/OCR 的纯截图
    public var isPureImage: Bool {
        guard isScreenshot else { return false }
        let t = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let src = sourceText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return t.isEmpty && (src.isEmpty || src.hasPrefix("（未能"))
    }

    public var excerpt: String {
        guard isBoundToContext else { return "" }
        return sourceText ?? ""
    }

    public var sortedThoughts: [Thought] {
        guard isBoundToContext else { return [] }
        return thoughts.sorted { $0.createdAt < $1.createdAt }
    }

    /// 用户可编辑的归类标签（§5.10）；不含来源 App
    public var userTags: [String] {
        guard isBoundToContext else { return [] }
        var result: [String] = []
        for raw in tags {
            let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, !Self.genericTagNames.contains(t) else { continue }
            if !result.contains(t) { result.append(t) }
        }
        return result
    }

    /// 只读来源展示名；空或「未命名*」不展示。
    /// 「截图」「选中文本」是合法来源哨兵，必须保留（扩展面板也会露出 #截图）。
    public var displaySourceName: String? {
        guard isBoundToContext else { return nil }
        let src = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !src.isEmpty else { return nil }
        let hidden: Set<String> = ["未命名", "未命名截图", "未命名摘录"]
        guard !hidden.contains(src) else { return nil }
        return src
    }

    /// 兼容旧调用：用户标签（最多 3 个）。列表/详情请改用 `userTags` + `displaySourceName`
    public var displayTags: [String] {
        Array(userTags.prefix(3))
    }

    /// 库内其他笔记用过的标签，按最近出现排序，排除本条已有
    public static func recentTags(
        excluding noteID: UUID,
        currentTags: [String],
        in context: ModelContext,
        limit: Int = 24
    ) -> [String] {
        var descriptor = FetchDescriptor<Note>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = 80
        let notes = (try? context.fetch(descriptor)) ?? []
        let owned = Set(currentTags)
        var seen: [String] = []
        for n in notes where n.id != noteID {
            guard n.isBoundToContext else { continue }
            for raw in n.tags {
                let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !t.isEmpty, !Self.genericTagNames.contains(t) else { continue }
                guard !owned.contains(t), !seen.contains(t) else { continue }
                seen.append(t)
                if seen.count >= limit { return seen }
            }
        }
        return seen
    }

    /// 用户明确写过的标题（详情页有则显示，无则跳过标题区）
    public var hasExplicitTitle: Bool {
        guard isBoundToContext, let title else { return false }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return !t.isEmpty && !Self.genericTagNames.contains(t)
    }

    /// 列表卡片标题：有显式标题用原文；无则取原文第一小句（≤16 字，仅展示，不进数据）
    public var displayTitle: String {
        guard isBoundToContext else { return "" }
        if hasExplicitTitle, let title {
            return title.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return Self.firstClause(from: sourceText)
    }

    /// 无标题速记的列表识别用派生标题（遇 `，。！？；、` 截断，上限 16 字）
    public static func firstClause(from source: String?) -> String {
        guard let raw = source?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              !raw.hasPrefix("（未能") else { return "" }
        let compact = raw.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let terminals: Set<Character> = ["，", "。", "！", "？", "；", "、", ",", ";", "!", "?"]
        let clause: String
        if let idx = compact.firstIndex(where: { terminals.contains($0) }) {
            clause = String(compact[..<idx])
        } else {
            clause = compact
        }
        let trimmed = clause.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.count > 16 {
            return String(trimmed.prefix(16)) + "…"
        }
        return trimmed
    }

    public var cardSummary: String {
        guard isBoundToContext else { return "" }
        if let latest = sortedThoughts.last?.text.trimmingCharacters(in: .whitespacesAndNewlines),
           !latest.isEmpty {
            return latest
        }
        let src = sourceText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if src.hasPrefix("（未能") { return "" }
        return src
    }
}
