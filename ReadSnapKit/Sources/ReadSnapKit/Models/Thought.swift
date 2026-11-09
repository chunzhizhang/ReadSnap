import Foundation
import SwiftData

@Model
public final class Thought {
    public var id: UUID = UUID()
    public var createdAt: Date = Date()
    /// 纯文字：打字 / 系统听写 / 粘贴，一律落这里
    public var text: String = ""
    public var note: Note?

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        text: String = ""
    ) {
        self.id = id
        self.createdAt = createdAt
        self.text = text
    }
}
