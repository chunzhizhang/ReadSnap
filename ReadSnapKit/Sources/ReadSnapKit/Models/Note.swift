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
    /// 扩展/主 App 录制的语音相对路径（App Group）
    public var audioPath: String?
    /// 有 audio 入库时暂存键盘想法，转写完成后再写入 thoughts
    public var pendingKeyboardThought: String?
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
        audioPath: String? = nil,
        pendingKeyboardThought: String? = nil,
        tags: [String] = [],
        source: String = ""
    ) {
        self.id = id
        self.createdAt = createdAt
        self.title = title
        self.sourceText = sourceText
        self.thoughts = thoughts
        self.imagePath = imagePath
        self.audioPath = audioPath
        self.pendingKeyboardThought = pendingKeyboardThought
        self.tags = tags
        self.source = source
    }

    public var bookTitle: String {
        tags.first ?? "未命名"
    }

    public var isScreenshot: Bool {
        imagePath != nil
    }

    public var excerpt: String {
        sourceText ?? ""
    }

    public var sortedThoughts: [Thought] {
        thoughts.sorted { $0.createdAt < $1.createdAt }
    }

    public var needsAudioTranscription: Bool {
        guard let audioPath, !audioPath.isEmpty else { return false }
        return thoughts.isEmpty
    }

    /// 列表/详情展示用标题（含语音提炼回退）
    public var displayTitle: String {
        if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return String(title.prefix(15))
        }
        if let voice = sortedThoughts.first(where: \.isVoice)?
            .text.trimmingCharacters(in: .whitespacesAndNewlines),
           !voice.isEmpty {
            return String(voice.prefix(15))
        }
        if let src = sourceText?.trimmingCharacters(in: .whitespacesAndNewlines), !src.isEmpty {
            return String(src.prefix(15))
        }
        return bookTitle
    }

    /// 标题是否来自语音想法（用于话筒图标）
    public var titleIsFromVoice: Bool {
        let t = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !t.isEmpty { return false }
        return sortedThoughts.contains(where: \.isVoice)
    }

    /// 卡片摘要：优先最新想法，否则原文；最多两行由 View 限制
    public var cardSummary: String {
        if let latest = sortedThoughts.last?.text.trimmingCharacters(in: .whitespacesAndNewlines),
           !latest.isEmpty {
            return latest
        }
        return sourceText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}
