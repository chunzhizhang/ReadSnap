//
//  ComposeSheet.swift
//  ReadSnap — §5.5 纯文字新建：首行标题，原文从第二行起；默认标签「手动创建」
//

import SwiftUI
import SwiftData
import ReadSnapKit

struct ComposeSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(LicenseStore.self) private var license
    var onDismiss: () -> Void
    /// 免费版达上限时回调，由列表页弹出付费墙
    var onFreeLimitReached: (() -> Void)? = nil

    @State private var text = ""
    @State private var tag = ""

    private var composeSplit: DerivedTitle.ComposeSplit {
        DerivedTitle.splitCompose(text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("compose.title")
                    .font(AppTheme.sans(12))
                    .foregroundStyle(AppTheme.inkMuted)
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppTheme.inkMuted)
                        .frame(width: 28, height: 28)
                        .background(Color.white)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(AppTheme.buttonBorder, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 14)

            ZStack(alignment: .topLeading) {
                TextEditor(text: $text)
                    .font(AppTheme.sans(15))
                    .foregroundStyle(AppTheme.ink)
                    .scrollContentBackground(.hidden)
                    .frame(height: 160)
                    .padding(10)

                if text.isEmpty {
                    Text("compose.placeholder")
                        .font(AppTheme.sans(14))
                        .foregroundStyle(Color(hex: 0x98937F))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 18)
                        .allowsHitTesting(false)
                }
            }
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(AppTheme.buttonBorder, lineWidth: 0.5)
            )

            Text(previewHint)
                .font(AppTheme.sans(11))
                .foregroundStyle(AppTheme.inkMuted)
                .padding(.top, 8)
                .frame(minHeight: 17)

            TextField("compose.tagPlaceholder", text: $tag)
                .font(AppTheme.sans(13))
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(AppTheme.buttonBorder, lineWidth: 0.5)
                )
                .padding(.top, 12)

            Button(action: save) {
                Text("compose.save")
                    .font(AppTheme.sans(15))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(AppTheme.cream)
                    .background(AppTheme.ink)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 14)
            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, 22)
        .padding(.top, 22)
        .padding(.bottom, 40)
        .background(AppTheme.sheetBackground)
    }

    private var previewHint: String {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return String(localized: "compose.previewEmpty")
        }
        let split = composeSplit
        if let title = split.title, split.sourceText != nil {
            return String(localized: "compose.previewTitle \(title)")
        }
        if let title = split.title {
            return String(localized: "compose.previewTitleOnly \(title)")
        }
        return String(localized: "compose.previewBodyOnly")
    }

    private func save() {
        let split = DerivedTitle.splitCompose(text)
        guard split.title != nil || split.sourceText != nil else { return }

        let countable = ShareInboxProcessor.countableNoteCount(in: modelContext)
        guard license.canCreateNote(currentCount: countable) else {
            onDismiss()
            onFreeLimitReached?()
            return
        }

        // 入库哨兵用中文；展示再本地化
        var label = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if label.isEmpty { label = "手动创建" }
        if label.hasPrefix("#") { label = String(label.dropFirst()) }

        let note = Note(
            title: split.title,
            sourceText: split.sourceText,
            tags: [label],
            source: "手动创建"
        )
        modelContext.insert(note)
        try? modelContext.save()
        Note.dismissTutorials(in: modelContext)
        license.updateCachedNoteCount(
            ShareInboxProcessor.countableNoteCount(in: modelContext)
        )
        onDismiss()
    }
}
