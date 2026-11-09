//
//  ExportSheet.swift
//  ReadSnap — §5.6：只确认格式 + 已选条数，不复述时间范围
//

import SwiftUI
import ReadSnapKit

enum ExportFormat: String, CaseIterable, Identifiable {
    case markdown
    case plain
    case image

    var id: String { rawValue }

    var title: String {
        switch self {
        case .markdown: String(localized: "Markdown")
        case .plain: String(localized: "纯文本")
        case .image: String(localized: "长图")
        }
    }
}

struct ExportSheet: View {
    let allNotes: [Note]
    let selectedIDs: Set<UUID>
    var onCancel: () -> Void
    var onExport: (ExportFormat, [Note]) -> Void

    @State private var format: ExportFormat = .markdown

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("导出")
                    .font(AppTheme.sans(15, weight: .medium))
                    .foregroundStyle(AppTheme.ink)
                Text("（已选 \(selectedIDs.count) 条）")
                    .font(AppTheme.sans(15))
                    .foregroundStyle(AppTheme.inkMuted)
            }
            .padding(.bottom, 14)

            HStack(spacing: 8) {
                ForEach(ExportFormat.allCases) { fmt in
                    Button {
                        format = fmt
                    } label: {
                        Text(fmt.title)
                            .font(AppTheme.sans(13))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .foregroundStyle(format == fmt ? AppTheme.cream : AppTheme.inkSecondary)
                            .background(format == fmt ? AppTheme.ink : Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(format == fmt ? AppTheme.ink : AppTheme.buttonBorder, lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 22)

            HStack(spacing: 12) {
                Button(action: onCancel) {
                    Text("取消")
                        .font(AppTheme.sans(15))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(AppTheme.inkSecondary)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(AppTheme.inkFaint, lineWidth: 0.5)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    let notes = allNotes.filter { selectedIDs.contains($0.id) }
                        .sorted { $0.createdAt > $1.createdAt }
                    onExport(format, notes)
                } label: {
                    Text("打包导出")
                        .font(AppTheme.sans(15))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(AppTheme.cream)
                        .background(AppTheme.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(selectedIDs.isEmpty)
                .opacity(selectedIDs.isEmpty ? 0.5 : 1)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 22)
        .padding(.bottom, 40)
        .background(AppTheme.sheetBackground)
    }
}
