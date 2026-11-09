//
//  ClipboardQuickNoteSheet.swift
//  ReadSnap — §5.9 / 原型「剪贴板速记」：原文整段搬运，标题·想法另框
//

import SwiftUI
import UIKit
import ReadSnapKit

struct ClipboardQuickNoteSheet: View {
    /// 已有原文，用于去重（面板打开后读到内容再比）
    var existingSourceTexts: Set<String>
    var onSave: (_ source: String, _ title: String?, _ thought: String?, _ tag: String) -> Void
    var onCancel: () -> Void

    @State private var sourceText = ""
    @State private var noteDraft = ""
    @State private var tag = "随手记"
    @State private var noteFocused = false
    @State private var didIngest = false
    @FocusState private var sourceFocused: Bool
    @FocusState private var draftFocused: Bool

    private var characterCount: Int {
        sourceText.filter { !$0.isWhitespace }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule()
                .fill(AppTheme.inkFaint)
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .padding(.bottom, 12)

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("clip.sheetTitle")
                        .font(AppTheme.sans(15, weight: .semibold))
                        .foregroundStyle(AppTheme.ink)
                    Text(String(localized: "clip.sheetSub \(characterCount)"))
                        .font(AppTheme.sans(11))
                        .foregroundStyle(AppTheme.inkFaint)
                }
                Spacer(minLength: 8)
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppTheme.inkMuted)
                        .frame(width: 28, height: 28)
                        .background(Color.white)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(AppTheme.buttonBorder, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("clip.cancel"))
            }

            // 原 文
            labelRow(titleKey: "clip.sourceLabel", hintKey: "clip.sourceHint")
                .padding(.top, 16)

            TextEditor(text: $sourceText)
                .font(AppTheme.serif(15.5))
                .foregroundStyle(AppTheme.sourceText)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 88, maxHeight: 240)
                .padding(.horizontal, 15)
                .padding(.vertical, 13)
                .background(Color(hex: 0xFDF8E9))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(AppTheme.gold)
                        .frame(width: 2.5)
                        .padding(.vertical, 4)
                }
                .focused($sourceFocused)

            // 标 题 · 想 法
            labelRow(titleKey: "clip.noteLabel", hintKey: "clip.noteHint")
                .padding(.top, 16)

            ZStack(alignment: .topLeading) {
                TextEditor(text: $noteDraft)
                    .font(AppTheme.sans(14))
                    .foregroundStyle(AppTheme.inkSecondary)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 62, maxHeight: 96)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .focused($draftFocused)
                    .onChange(of: draftFocused) { _, on in noteFocused = on }

                if noteDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("clip.notePh1")
                            .font(AppTheme.sans(14))
                            .foregroundStyle(Color(hex: 0x98937F))
                        Text("clip.notePh2")
                            .font(AppTheme.sans(11))
                            .foregroundStyle(Color(hex: 0xBEBAAE))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .allowsHitTesting(false)
                }
            }
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(noteFocused || draftFocused ? Color(hex: 0x854F0B) : Color(hex: 0xE4DFD0), lineWidth: 0.5)
            )

            HStack(spacing: 8) {
                HStack(spacing: 1) {
                    Text("#")
                        .font(AppTheme.sans(12))
                        .foregroundStyle(AppTheme.chipInk)
                    TextField("clip.tagDefault", text: $tag)
                        .font(AppTheme.sans(12))
                        .foregroundStyle(AppTheme.chipInk)
                        .frame(width: 72)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(AppTheme.chipFill)
                .clipShape(Capsule())

                Text("clip.tagHint")
                    .font(AppTheme.sans(11))
                    .foregroundStyle(AppTheme.inkFaint)
                Spacer(minLength: 0)
            }
            .padding(.top, 16)

            Button(action: save) {
                Text("clip.save")
                    .font(AppTheme.sans(15))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .foregroundStyle(AppTheme.cream)
                    .background(AppTheme.ink)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 18)
            .disabled(sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 28)
        .background(AppTheme.sheetBackground)
        .onAppear(perform: ingestPasteboardIfNeeded)
    }

    private func labelRow(titleKey: LocalizedStringKey, hintKey: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(titleKey)
                .font(AppTheme.sans(10, weight: .medium))
                .foregroundStyle(AppTheme.goldMuted)
                .tracking(2)
            Text(hintKey)
                .font(AppTheme.sans(11))
                .foregroundStyle(Color(hex: 0xBFB7A3))
            Spacer(minLength: 0)
        }
    }

    /// 面板出现后再读 string，触发系统「允许粘贴」；判定前只用 hasStrings
    private func ingestPasteboardIfNeeded() {
        guard !didIngest else { return }
        didIngest = true
        // 原样进框，不做段落清洗
        let raw = UIPasteboard.general.string ?? ""
        if ClipboardContentFilter.shouldReject(raw, existingSources: existingSourceTexts) {
            onCancel()
            return
        }
        sourceText = raw
        tag = String(localized: "clip.tagDefault")
    }

    private func save() {
        // 保存时空原文 = 取消
        let source = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty else {
            onCancel()
            return
        }
        let parts = SmartSplit.split(noteDraft)
        var label = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if label.isEmpty { label = String(localized: "clip.tagDefault") }
        if label.hasPrefix("#") { label = String(label.dropFirst()) }
        onSave(source, parts.title, parts.thought, label)
    }
}

// MARK: - Filter（内容在面板内读到之后再判；过短/验证码/URL 等直接取消）

enum ClipboardContentFilter {
    static func shouldReject(_ raw: String, existingSources: Set<String>) -> Bool {
        let compacted = raw.filter { !$0.isWhitespace }
        if compacted.count < 5 { return true }

        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }

        if existingSources.contains(trimmed) || existingSources.contains(raw) {
            return true
        }

        // 纯数字 4–8 位（验证码）
        if trimmed.range(of: #"^\d{4,8}$"#, options: .regularExpression) != nil {
            return true
        }
        // 单行 URL
        if !trimmed.contains(where: \.isNewline),
           let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            return true
        }
        // 邮箱
        if trimmed.range(
            of: #"^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil {
            return true
        }
        // 电话/纯数字串
        let digits = trimmed.filter(\.isNumber)
        if digits.count >= 7,
           trimmed.range(of: #"^[\d\s\-+()]+$"#, options: .regularExpression) != nil {
            return true
        }
        return false
    }
}
