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
    /// 扩展无法录音：主 App 打开后提示补录
    public var needsInAppVoice: Bool = false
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
        needsInAppVoice: Bool = false,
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
        self.needsInAppVoice = needsInAppVoice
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

    public var needsAudioTranscription: Bool {
        guard let audioPath, !audioPath.isEmpty else { return false }
        return thoughts.isEmpty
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
            // 有书名/来源时仍可带一个截图标记；纯图则只留这一个
            if result.isEmpty || result.count < 3 {
                result.append("截图")
            }
        }
        return Array(result.prefix(3))
    }

    /// 列表/详情展示用标题；纯图返回空，由 UI 显示「纯图片」
    public var displayTitle: String {
        if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !Self.genericTagNames.contains(t) {
                return String(t.prefix(15))
            }
        }
        if let voice = sortedThoughts.first(where: \.isVoice)?
            .text.trimmingCharacters(in: .whitespacesAndNewlines),
           !voice.isEmpty {
            return String(voice.prefix(15))
        }
        if let src = sourceText?.trimmingCharacters(in: .whitespacesAndNewlines),
           !src.isEmpty, !src.hasPrefix("（未能") {
            return String(src.prefix(15))
        }
        return ""
    }

    public var titleIsFromVoice: Bool {
        let t = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !t.isEmpty { return false }
        return sortedThoughts.contains(where: \.isVoice)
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
