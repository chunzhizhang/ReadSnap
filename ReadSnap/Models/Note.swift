//
//  Note.swift
//  ReadSnap
//

import Foundation
import SwiftData

@Model
final class Note {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    /// 原文区：OCR 文本或选中文本；纯随手记时为用户输入的正文
    var sourceText: String?
    /// 用户想法，一笔记可以有 0..n 条
    @Relationship(deleteRule: .cascade, inverse: \Thought.note)
    var thoughts: [Thought] = []
    /// 截图本地相对路径；nil 表示纯文本笔记
    var imagePath: String?
    /// 自动/手动标签（含书名等）
    var tags: [String] = []
    /// 来源标识，如 "番茄小说" / "微信读书" / "随手记"
    var source: String = ""

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        sourceText: String? = nil,
        thoughts: [Thought] = [],
        imagePath: String? = nil,
        tags: [String] = [],
        source: String = ""
    ) {
        self.id = id
        self.createdAt = createdAt
        self.sourceText = sourceText
        self.thoughts = thoughts
        self.imagePath = imagePath
        self.tags = tags
        self.source = source
    }

    var bookTitle: String {
        tags.first ?? "未命名"
    }

    var isScreenshot: Bool {
        imagePath != nil
    }

    var excerpt: String {
        sourceText ?? ""
    }

    var sortedThoughts: [Thought] {
        thoughts.sorted { $0.createdAt < $1.createdAt }
    }
}
