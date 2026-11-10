//
//  ClipboardQuickNoteSheet.swift
//  ReadSnap — §5.9 / v7.0：原文整段 + 单行选填标题，不收想法
//

import SwiftUI
import UIKit
import ReadSnapKit

struct ClipboardQuickNoteSheet: View {
    var existingSourceTexts: Set<String>
    var onSave: (_ source: String, _ title: String?, _ tag: String) -> Void
    var onCancel: () -> Void

    @State private var sourceText = ""
    @State private var titleDraft = ""
    @State private var tag = "随手记"
    @State private var didIngest = false
    @FocusState private var sourceFocused: Bool
    @FocusState private var titleFocused: Bool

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

            labelRow(titleKey: "clip.noteLabel", hintKey: "clip.noteHint")
                .padding(.top, 16)

            TextField("", text: $titleDraft)
                .font(AppTheme.sans(14))
                .foregroundStyle(AppTheme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(titleFocused ? Color(hex: 0x854F0B) : Color(hex: 0xE4DFD0), lineWidth: 0.5)
                )
                .overlay(alignment: .leading) {
                    if titleDraft.isEmpty {
                        Text("clip.notePh")
                            .font(AppTheme.sans(14))
                            .foregroundStyle(Color(hex: 0x98937F))
                            .padding(.horizontal, 14)
                            .allowsHitTesting(false)
                    }
                }
                .focused($titleFocused)
                .submitLabel(.done)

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

    private func ingestPasteboardIfNeeded() {
        guard !didIngest else { return }
        didIngest = true
        let raw = UIPasteboard.general.string ?? ""
        if ClipboardContentFilter.shouldReject(raw, existingSources: existingSourceTexts) {
            onCancel()
            return
        }
        sourceText = raw
        // 输入框展示当前语言文案；入库时再归一成哨兵「随手记」
        tag = String(localized: "clip.tagDefault")
    }

    private func save() {
        let source = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty else {
            onCancel()
            return
        }
        let title = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        var label = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if label.hasPrefix("#") { label = String(label.dropFirst()) }
        if label.isEmpty || Self.isClipboardDefaultTag(label) {
            label = "随手记"
        }
        onSave(source, title.isEmpty ? nil : title, label)
    }

    /// 各语言下的默认速记标签都归一成中文哨兵
    private static func isClipboardDefaultTag(_ label: String) -> Bool {
        let known: Set<String> = [
            "随手记",
            "Quick note",
            "クイックメモ",
            String(localized: "clip.tagDefault"),
        ]
        return known.contains(label)
    }
}

enum ClipboardContentFilter {
    static func shouldReject(_ raw: String, existingSources: Set<String>) -> Bool {
        let compacted = raw.filter { !$0.isWhitespace }
        if compacted.count < 5 { return true }

        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }

        if existingSources.contains(trimmed) || existingSources.contains(raw) {
            return true
        }

        if trimmed.range(of: #"^\d{4,8}$"#, options: .regularExpression) != nil {
            return true
        }
        if !trimmed.contains(where: \.isNewline),
           let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            return true
        }
        if trimmed.range(
            of: #"^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$"#,
            options: [.regularExpression, .caseInsensitive]
        ) != nil {
            return true
        }
        let digits = trimmed.filter(\.isNumber)
        if digits.count >= 7,
           trimmed.range(of: #"^[\d\s\-+()]+$"#, options: .regularExpression) != nil {
            return true
        }
        return false
    }
}
