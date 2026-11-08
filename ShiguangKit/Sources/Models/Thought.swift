import Foundation
import SwiftData

@Model
public final class Thought {
    public var id: UUID = UUID()
    public var createdAt: Date = Date()
    public var text: String = ""
    /// 决定详情页图标：麦克风 vs 键盘
    public var isVoice: Bool = false
    public var note: Note?

    public init(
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
