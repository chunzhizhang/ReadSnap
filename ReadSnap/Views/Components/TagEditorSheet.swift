//
//  TagEditorSheet.swift
//  ReadSnap — §5.10 / v7.3：半屏标签编辑器（增删即时写入）
//

import SwiftUI
import SwiftData
import ReadSnapKit

struct TagEditorSheet: View {
    @Bindable var note: Note
    var onDismiss: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var draft = ""
    @FocusState private var inputFocused: Bool

    private var currentTags: [String] { note.userTags }

    private var recentTags: [String] {
        Note.recentTags(
            excluding: note.id,
            currentTags: currentTags,
            in: modelContext
        )
    }

    private var canAdd: Bool {
        !normalized(draft).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("detail.tagSheetTitle")
                        .font(AppTheme.sans(15, weight: .semibold))
                        .foregroundStyle(AppTheme.ink)
                    Text("detail.tagSheetSub")
                        .font(AppTheme.sans(11))
                        .foregroundStyle(AppTheme.inkFaint)
                }
                Spacer(minLength: 8)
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
                .accessibilityLabel(Text("detail.tagClose"))
            }

            currentTagsSection
                .padding(.top, 16)

            inputRow
                .padding(.top, 12)

            if !recentTags.isEmpty {
                Text("detail.tagRecent")
                    .font(AppTheme.sans(10, weight: .medium))
                    .foregroundStyle(AppTheme.goldMuted)
                    .tracking(2)
                    .padding(.top, 18)
                    .padding(.bottom, 8)

                ChipFlowLayout(spacing: 7) {
                    ForEach(recentTags, id: \.self) { tag in
                        Button {
                            addTag(tag)
                        } label: {
                            Text("#\(L10n.displayTag(tag))")
                                .font(AppTheme.sans(12))
                                .foregroundStyle(AppTheme.inkSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(AppTheme.chipGrayFill, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // 增删已即时写入；底部「完成」= 关闭面板（与原型一致）
            Button(action: onDismiss) {
                Text("detail.done")
                    .font(AppTheme.sans(15))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(AppTheme.cream)
                    .background(AppTheme.ink)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 20)
        }
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 28)
        .background(AppTheme.sheetBackground)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                inputFocused = true
            }
        }
    }

    @ViewBuilder
    private var currentTagsSection: some View {
        if currentTags.isEmpty {
            Text("detail.tagEmpty")
                .font(AppTheme.sans(12))
                .foregroundStyle(Color(hex: 0xBFB7A3))
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: 30)
        } else {
            ChipFlowLayout(spacing: 7) {
                ForEach(Array(currentTags.enumerated()), id: \.offset) { index, tag in
                    HStack(spacing: 5) {
                        Text("#\(L10n.displayTag(tag))")
                            .font(AppTheme.sans(12.5))
                            .foregroundStyle(AppTheme.chipInk)
                        Button {
                            removeTag(at: index)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(AppTheme.chipInk)
                                .frame(width: 15, height: 15)
                                .background(AppTheme.chipInk.opacity(0.16))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            Text(String(localized: "detail.tagDeleteA11y \(L10n.displayTag(tag))"))
                        )
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, 8)
                    .padding(.vertical, 6)
                    .background(AppTheme.detailChipFill, in: Capsule())
                }
            }
            .frame(minHeight: 30, alignment: .topLeading)
        }
    }

    private var inputRow: some View {
        HStack(spacing: 8) {
            TextField("detail.tagInputPh", text: $draft)
                .font(AppTheme.sans(14))
                .foregroundStyle(AppTheme.sourceText)
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(inputFocused ? Color(hex: 0x854F0B) : AppTheme.buttonBorder, lineWidth: 0.5)
                )
                .focused($inputFocused)
                .submitLabel(.done)
                .onSubmit { addFromInput() }

            Button(action: addFromInput) {
                Text("detail.tagAddBtn")
                    .font(AppTheme.sans(13.5))
                    .foregroundStyle(AppTheme.goldInk)
                    .padding(.horizontal, 18)
                    .frame(height: 42)
                    .background(Color(hex: 0xE9DFC4))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!canAdd)
            .opacity(canAdd ? 1 : 0.4)
        }
    }

    private func normalized(_ raw: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("#") { t = String(t.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines) }
        return t
    }

    private func addFromInput() {
        addTag(draft)
        draft = ""
        inputFocused = true
    }

    private func addTag(_ raw: String) {
        let t = normalized(raw)
        guard !t.isEmpty else { return }
        var next = note.tags
        if next.contains(t) {
            draft = ""
            return
        }
        next.append(t)
        note.tags = next
        try? modelContext.save()
        draft = ""
    }

    private func removeTag(at index: Int) {
        let visible = currentTags
        guard visible.indices.contains(index) else { return }
        let target = visible[index]
        note.tags = note.tags.filter { $0 != target }
        try? modelContext.save()
    }
}
