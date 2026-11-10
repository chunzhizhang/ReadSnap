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
    /// 速记刚保存：琥珀描边约 1.9s
    var isFresh: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !note.displayTags.isEmpty {
                ChipFlowLayout(spacing: 6) {
                    ForEach(Array(note.displayTags.enumerated()), id: \.offset) { index, tag in
                        ChipView(
                            text: chipLabel(for: tag),
                            style: style(for: tag, index: index)
                        )
                    }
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

    private func style(for tag: String, index: Int) -> ChipView.Style {
        if tag == "截图" { return .badge }
        if tag.hasPrefix("《") { return .book }
        if index == 0 { return .book }
        return .source
    }

    /// 原型：`#《书名》` / `# 来自 来源` / `#截图`（哨兵用中文比对，展示再本地化）
    private func chipLabel(for tag: String) -> String {
        if tag == "截图" || tag == "教程" || tag == "手动创建" || tag.hasPrefix("《") {
            return "#\(L10n.displayTag(tag))"
        }
        return "# \(String(localized: "list.from \(L10n.displayTag(tag))"))"
    }

    private var thoughtLabel: String {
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

private struct ChipFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: proposal, subviews: subviews)
        for (index, frame) in result.frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        let maxWidth = proposal.width ?? .infinity
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
        }

        return (CGSize(width: maxX, height: y + rowHeight), frames)
    }
}
