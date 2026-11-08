//
//  SampleData.swift
//  ReadSnap
//

import Foundation
import SwiftData
import ReadSnapKit

enum SampleData {
    static func seedIfNeeded(context: ModelContext) {
        let descriptor = FetchDescriptor<Note>()
        let count = (try? context.fetchCount(descriptor)) ?? 0
        guard count == 0 else { return }

        let cal = Calendar.current

        let n1 = Note(
            createdAt: date(cal, 2026, 11, 8, 22, 0),
            title: "舒适区边缘的刻意练习",
            sourceText: "真正的成长不是焦虑地追赶，而是舒适区边缘的刻意练习。每一次把知识转化为行动，神经元之间的连接才会真正建立。",
            imagePath: "sample/shot-cognitive",
            tags: ["《认知觉醒》"],
            source: "番茄小说"
        )
        let t1 = Thought(
            createdAt: date(cal, 2026, 11, 8, 22, 3),
            text: "这段让我想到最近学英语的事，我总是停在“收藏了就算学会了”，其实行动才是关键。明天开始每天用新学的表达造三个句子。",
            isVoice: true
        )
        n1.thoughts = [t1]

        let n2 = Note(
            createdAt: date(cal, 2026, 11, 7, 8, 30),
            title: "把自己产品化",
            sourceText: "把自己产品化：找到独属于你的知识、热情和责任感的交集，然后放大它。",
            tags: ["《纳瓦尔宝典》"],
            source: "微信读书"
        )
        let t2 = Thought(
            createdAt: date(cal, 2026, 11, 7, 8, 41),
            text: "“产品化” = 代码 + 媒体，边际成本为零的杠杆，跟现在的公众号实验正好对上。",
            isVoice: false
        )
        n2.thoughts = [t2]

        let n3 = Note(
            createdAt: date(cal, 2026, 11, 6, 21, 15),
            title: "无数偶然汇成的洪流",
            sourceText: "整个人类历史也是偶然，无数偶然汇成的洪流造就了眼前的一切。",
            imagePath: "sample/shot-santi",
            tags: ["《三体》"],
            source: "截图"
        )

        let n4 = Note(
            createdAt: date(cal, 2026, 10, 30, 9, 12),
            title: "土地金融的本质",
            sourceText: "土地金融的本质，是把未来的土地收益贴现到今天，用于当期的城市化和工业投资。",
            tags: ["《置身事内》"],
            source: "微信读书"
        )
        let t4 = Thought(
            createdAt: date(cal, 2026, 10, 30, 9, 20),
            text: "地方政府扩张的逻辑听懂了，回头把第二章的城投债部分再读一遍。",
            isVoice: true
        )
        n4.thoughts = [t4]

        for note in [n1, n2, n3, n4] {
            context.insert(note)
        }
        try? context.save()
    }

    private static func date(
        _ cal: Calendar,
        _ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int
    ) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min)) ?? Date()
    }
}
