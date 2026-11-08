//
//  ComposeSheet.swift
//  ReadSnap — §5.5 纯文字新建：一框两用 + 智能切分预览
//

import SwiftUI
import SwiftData
import ReadSnapKit

struct ComposeSheet: View {
    @Environment(\.modelContext) private var modelContext
    var onDismiss: () -> Void

    @State private var text = ""
    @State private var tag = ""

    private var split: SmartSplit.Result {
        SmartSplit.split(text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("随手记一笔")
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
                    VStack(alignment: .leading, spacing: 2) {
                        Text("给这段文字起个名")
                            .font(AppTheme.sans(14))
                            .foregroundStyle(Color(hex: 0x98937F))
                        Text("换行写想法…")
                            .font(AppTheme.sans(11))
                            .foregroundStyle(Color(hex: 0xBEBAAE))
                    }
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

            Text(split.previewLine)
                .font(AppTheme.sans(11))
                .foregroundStyle(AppTheme.inkMuted)
                .padding(.top, 8)
                .frame(minHeight: 17)

            HStack(spacing: 10) {
                TextField("标签（默认 #随手记）", text: $tag)
                    .font(AppTheme.sans(13))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(AppTheme.buttonBorder, lineWidth: 0.5)
                    )

                Circle()
                    .fill(AppTheme.ink)
                    .frame(width: 44, height: 44)
                    .overlay {
                        Image(systemName: "mic")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(AppTheme.cream)
                    }
                    .opacity(0.35)
            }
            .padding(.top, 12)

            Button(action: save) {
                Text("保存")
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

    private func save() {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        var label = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if label.isEmpty { label = "随手记" }
        if label.hasPrefix("#") { label = String(label.dropFirst()) }

        let parts = SmartSplit.split(body)
        let note = Note(
            title: parts.title,
            sourceText: parts.thought ?? parts.title,
            tags: [label],
            source: "随手记"
        )
        if let thought = parts.thought, !thought.isEmpty, parts.title != nil {
            // 有明确想法时写入 thoughts；仅标题时 sourceText 已是标题内容
            note.thoughts = [Thought(text: thought, isVoice: false)]
            note.sourceText = thought
        }
        modelContext.insert(note)
        try? modelContext.save()
        onDismiss()
    }
}
