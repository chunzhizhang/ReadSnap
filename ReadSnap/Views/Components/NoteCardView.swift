//
//  NoteCardView.swift
//  ReadSnap
//

import SwiftUI
import ReadSnapKit

struct NoteCardView: View {
    let note: Note
    var isSelecting: Bool = false
    var isSelected: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                if isSelecting {
                    selectionCheck
                        .padding(.top, 2)
                }

                VStack(alignment: .leading, spacing: 0) {
                    FlowChips {
                        ChipView(text: "#\(note.bookTitle)", style: .book)
                        ChipView(text: "# 来自 \(note.source)", style: .source)
                        if note.isScreenshot {
                            ChipView(text: "截图", style: .badge)
                        }
                    }
                    .padding(.bottom, 10)

                    Text(note.excerpt)
                        .font(AppTheme.serif(15))
                        .foregroundStyle(AppTheme.excerpt)
                        .lineSpacing(15 * 0.75)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack {
                        Text(DateFormatters.noteCard.string(from: note.createdAt))
                        Spacer()
                        Text(thoughtLabel)
                    }
                    .font(AppTheme.sans(11))
                    .foregroundStyle(AppTheme.inkFaint)
                    .padding(.top, 12)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isSelecting ? AppTheme.selectBorder : AppTheme.cardBorder, lineWidth: 0.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var thoughtLabel: String {
        let count = note.thoughts.count
        return count > 0 ? "\(count) 条想法" : "待补充想法"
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

/// 简易横向换行 chips
private struct FlowChips<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        // iOS 16+ Layout；用 LazyVGrid 单列 flow 简化为 HStack wrap 近似
        // 原型卡片 chips 通常一行内放得下，用自适应换行
        ChipFlowLayout(spacing: 6) {
            content
        }
    }
}

private struct ChipFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrange(proposal: proposal, subviews: subviews)
        return result.size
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
