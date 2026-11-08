//
//  Thought.swift
//  ReadSnap
//

import Foundation
import SwiftData

@Model
final class Thought {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var text: String = ""
    /// 决定详情页图标：麦克风 vs 键盘
    var isVoice: Bool = false
    var note: Note?

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        text: String = "",
        isVoice: Bool = false
    ) {
        self.id = id
        self.createdAt = createdAt
        self.text = text
        self.isVoice = isVoice
    }
}
