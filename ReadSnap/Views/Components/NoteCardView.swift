//
//  NoteCardView.swift
//  ReadSnap — 对齐原型 .note-card：标签 → 标题 → 摘要 → 底栏
//

import SwiftUI
import ReadSnapKit

struct NoteCardView: View {
    let note: Note
    var isSelecting: Bool = false
    var isSelected: Bool = false
    /// 刚保存时的短暂琥珀描边（可选）
    var isFresh: Bool = false

    var body: some View {
        if note.isBoundToContext {
            cardBody
        }
    }

    private var cardBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            // v7.3：单行「首个标签 + 来源」；无标签不占位，来源照常
            if note.userTags.first != nil || note.displaySourceName != nil || note.isScreenshot {
                HStack(spacing: 6) {
                    if let tag = note.userTags.first {
                        Text("#\(L10n.displayTag(tag))")
                            .font(AppTheme.sans(12))
                            .foregroundStyle(AppTheme.chipInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(AppTheme.chipFill, in: Capsule())
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .layoutPriority(0)
                    }
                    if note.displaySourceName != nil || note.isScreenshot {
                        HStack(spacing: 4) {
                            if note.isScreenshot {
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 11))
                                    .accessibilityLabel(Text("截图"))
                            }
                            Text(L10n.displayTag(note.displaySourceName ?? "截图"))
                                .lineLimit(1)
                        }
                        .font(AppTheme.sans(12))
                        .foregroundStyle(AppTheme.inkSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(AppTheme.chipGrayFill, in: Capsule())
                        .layoutPriority(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.trailing, isSelecting ? 30 : 0)
                .padding(.bottom, 8)
            }

            Group {
                if note.displayTitle.isEmpty {
                    Text("纯图片")
                        .font(AppTheme.sans(15, weight: .medium))
                        .foregroundStyle(AppTheme.inkFaint)
                } else {
                    Text(note.displayTitle)
                        .font(AppTheme.sans(15, weight: .medium))
                        .foregroundStyle(AppTheme.ink)
                        .lineSpacing(15 * 0.5)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.trailing, isSelecting ? 28 : 0)
            .padding(.bottom, 5)

            if !note.cardSummary.isEmpty {
                Text(note.cardSummary)
                    .font(AppTheme.sans(13))
                    .foregroundStyle(AppTheme.inkMuted)
                    .lineSpacing(13 * 0.65)
                    .lineLimit(note.displayTitle.count > 34 ? 1 : 2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Text(DateFormatters.noteCard.string(from: note.createdAt))
                    .foregroundStyle(AppTheme.inkFaint)
                Spacer()
                Text(thoughtLabel)
                    .foregroundStyle(note.thoughts.isEmpty ? AppTheme.dividerGold : AppTheme.inkFaint)
            }
            .font(AppTheme.sans(11))
            .padding(.top, 10)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(
                    isFresh ? AppTheme.gold
                        : (isSelecting ? AppTheme.selectBorder : AppTheme.cardBorder),
                    lineWidth: isFresh ? 1 : 0.5
                )
        )
        .shadow(color: isFresh ? AppTheme.gold.opacity(0.16) : .clear, radius: 2, y: 0)
        .overlay(alignment: .topTrailing) {
            if isSelecting {
                selectionCheck
                    .padding(.top, 16)
                    .padding(.trailing, 16)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var thoughtLabel: String {
        guard note.isBoundToContext else { return String(localized: "待补充想法") }
        let count = note.thoughts.count
        return count > 0
            ? String(localized: "\(count) 条想法")
            : String(localized: "待补充想法")
    }

    private var selectionCheck: some View {
        ZStack {
            Circle()
                .fill(isSelected ? AppTheme.ink : Color.white)
                .frame(width: 22, height: 22)
            Circle()
                .stroke(isSelected ? AppTheme.ink : AppTheme.inkFaint, lineWidth: 1.5)
                .frame(width: 22, height: 22)
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(AppTheme.cream)
            }
        }
    }
}
