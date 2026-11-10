//
//  SampleData.swift
//  ReadSnap — 空库时插入一篇本地化教程；用户首条真实笔记后自动消失
//

import Foundation
import SwiftData
import ReadSnapKit

enum SampleData {
    private static let legacyDemoTitles: Set<String> = [
        "舒适区边缘的刻意练习",
        "把自己产品化",
        "无数偶然汇成的洪流",
        "土地金融的本质",
    ]

    static func seedIfNeeded(context: ModelContext) {
        removeLegacyDemoNotes(context: context)

        let all = (try? context.fetch(FetchDescriptor<Note>())) ?? []
        let hasReal = all.contains { !$0.isTutorial }
        if hasReal {
            Note.dismissTutorials(in: context)
            return
        }

        if all.contains(where: \.isTutorial) { return }

        let content = TutorialContent.current()
        let base = Date()
        let thoughts = content.thoughts.enumerated().map { index, text in
            Thought(
                createdAt: base.addingTimeInterval(TimeInterval(index + 1)),
                text: text
            )
        }
        let note = Note(
            createdAt: base,
            title: content.title,
            sourceText: content.sourceText,
            thoughts: thoughts,
            tags: ["教程"],
            source: "",
            isTutorial: true
        )
        context.insert(note)
        try? context.save()
    }

    /// 清掉早期内置的演示书摘（按标题 / sample 图路径识别）
    private static func removeLegacyDemoNotes(context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<Note>())) ?? []
        let demos = all.filter { note in
            if note.isTutorial { return false }
            if let title = note.title, legacyDemoTitles.contains(title) { return true }
            if let path = note.imagePath, path.hasPrefix("sample/") { return true }
            return false
        }
        guard !demos.isEmpty else { return }
        for note in demos {
            context.delete(note)
        }
        try? context.save()
    }
}

private struct TutorialContent {
    let title: String
    let sourceText: String
    let thoughts: [String]

    static func current() -> TutorialContent {
        switch L10n.language {
        case .zh: return .zh
        case .ja: return .ja
        case .en: return .en
        }
    }

    static let zh = TutorialContent(
        title: "👋 欢迎使用 ReadSnap，如何开启极速采集？",
        sourceText: "在这里，你不需要复杂的排版，只需专注于捕捉阅读时的灵感瞬间。",
        thoughts: [
            "📸 截图收集：在番茄小说或任意阅读 App 截图，点击分享，选择 ReadSnap，我会自动帮你提取文字并存入。",
            "📋 剪贴板拦截：遇到无法分享的文字？长按复制，切回 App，我会自动弹出提示帮你瞬间保存。",
            "📤 数据自由：所有内容纯本地存储，无账号无云端。随时一键打包导出为 Markdown 文件。",
            "💡 当你创建第一条真实笔记后，这条教程会自动消失。现在，去试试吧！",
        ]
    )

    static let en = TutorialContent(
        title: "👋 Welcome to ReadSnap. Ready to capture?",
        sourceText: "No complex formatting here. Just focus on capturing your sparks of inspiration while reading.",
        thoughts: [
            "📸 Capture Screenshots: Take a screenshot in any reading app, tap Share, and select ReadSnap. We'll extract the text and save it instantly.",
            "📋 Clipboard Magic: App blocking the share sheet? Just copy the text, switch back to ReadSnap, and we'll automatically grab it for you.",
            "📤 Data Freedom: 100% local storage. No account, no cloud. Export everything to Markdown anytime.",
            "💡 This tutorial will disappear automatically once you create your first real note. Now, go ahead and try it!",
        ]
    )

    static let ja = TutorialContent(
        title: "👋 ReadSnapへようこそ。キャプチャの始め方",
        sourceText: "複雑なレイアウトは不要です。読書中に閃いたインスピレーションを捉えることだけに集中できます。",
        thoughts: [
            "📸 スクショの収集：読書アプリでスクリーンショットを撮り、「共有」からReadSnapを選択。テキストを自動抽出して瞬時に保存します。",
            "📋 クリップボードの自動キャッチ：共有できないアプリは？テキストをコピーしてReadSnapを開くだけで、自動的に読み取って保存します。",
            "📤 データの自由：100%ローカル保存。アカウント不要、クラウドなし。いつでもMarkdown形式で一括エクスポートできます。",
            "💡 初めての実際のノートを作成すると、このチュートリアルは自動的に消えます。さあ、試してみましょう！",
        ]
    )
}
