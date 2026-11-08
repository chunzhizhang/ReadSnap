//
//  ChipView.swift
//  ReadSnap
//

import SwiftUI
import ReadSnapKit

struct ChipView: View {
    enum Style {
        case book
        case source
        case badge
        case detail
    }

    let text: String
    var style: Style = .book

    var body: some View {
        Text(text)
            .font(AppTheme.sans(style == .badge ? 10 : 12))
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(background, in: Capsule())
    }

    private var background: Color {
        switch style {
        case .book, .detail: return style == .detail ? AppTheme.detailChipFill : AppTheme.chipFill
        case .source, .badge: return AppTheme.chipGrayFill
        }
    }

    private var foreground: Color {
        switch style {
        case .book, .detail: return AppTheme.chipInk
        case .source, .badge: return AppTheme.inkSecondary
        }
    }
}
