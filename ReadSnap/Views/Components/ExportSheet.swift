//
//  ExportSheet.swift
//  ReadSnap
//

import SwiftUI
import ReadSnapKit

enum ExportFormat: String, CaseIterable, Identifiable {
    case markdown = "Markdown"
    case plain = "纯文本"
    case image = "长图"

    var id: String { rawValue }
}

enum ExportRange: String, CaseIterable, Identifiable {
    case month = "本月"
    case week = "最近 7 天"
    case all = "全部"

    var id: String { rawValue }
}

struct ExportSheet: View {
    let allNotes: [Note]
    @Binding var selectedIDs: Set<UUID>
    var onCancel: () -> Void
    var onExport: (ExportFormat, [Note]) -> Void

    @State private var format: ExportFormat = .markdown
    @State private var range: ExportRange?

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
                        Text(fmt.rawValue)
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
            .padding(.bottom, 16)

            Text("按时间范围快速选择")
                .font(AppTheme.sans(12))
                .foregroundStyle(AppTheme.inkMuted)
                .padding(.bottom, 10)

            HStack(spacing: 8) {
                ForEach(ExportRange.allCases) { r in
                    Button {
                        applyRange(r)
                    } label: {
                        Text(r.rawValue)
                            .font(AppTheme.sans(12))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .foregroundStyle(range == r ? AppTheme.chipInk : AppTheme.inkSecondary)
                            .background(range == r ? AppTheme.chipFill : Color.white)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(range == r ? AppTheme.gold : AppTheme.buttonBorder, lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 18)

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
                    Text("开始导出")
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

    private func applyRange(_ r: ExportRange) {
        range = r
        let cal = Calendar.current
        let now = Date()
        selectedIDs = Set(allNotes.filter { note in
            switch r {
            case .all:
                return true
            case .month:
                return cal.isDate(note.createdAt, equalTo: now, toGranularity: .month)
            case .week:
                guard let start = cal.date(byAdding: .day, value: -7, to: now) else { return false }
                return note.createdAt >= start
            }
        }.map(\.id))
    }
}

enum NoteExporter {
    static func markdown(for notes: [Note]) -> String {
        notes.map { note in
            var lines: [String] = []
            let date = DateFormatters.noteCard.string(from: note.createdAt)
            let book = note.bookTitle ?? (note.displayTitle.isEmpty ? "纯图片" : note.displayTitle)
            lines.append("## \(date) · \(book) · 来自 \(note.source)")
            if note.isScreenshot, let path = note.imagePath {
                lines.append("> 原文（截图已附：\(path.components(separatedBy: "/").last ?? path)）")
            } else {
                lines.append("> 原文")
            }
            if let text = note.sourceText, !text.isEmpty {
                lines.append(text)
            }
            lines.append("")
            for thought in note.sortedThoughts {
                let prefix = thought.isVoice ? "💬 语音" : "⌨️ 键盘"
                let time = DateFormatters.timeOnly.string(from: thought.createdAt)
                lines.append("- \(prefix) · \(time)：\(thought.text)")
            }
            return lines.joined(separator: "\n")
        }
        .joined(separator: "\n\n")
    }

    static func plainText(for notes: [Note]) -> String {
        notes.map { note in
            var lines: [String] = []
            let book = note.bookTitle ?? (note.displayTitle.isEmpty ? "纯图片" : note.displayTitle)
            lines.append("\(DateFormatters.noteCard.string(from: note.createdAt)) · \(book) · 来自 \(note.source)")
            lines.append(String(repeating: "—", count: 24))
            if let text = note.sourceText, !text.isEmpty {
                lines.append(text)
            }
            for thought in note.sortedThoughts {
                let kind = thought.isVoice ? "语音" : "键盘"
                lines.append("[\(kind)] \(thought.text)")
            }
            return lines.joined(separator: "\n")
        }
        .joined(separator: "\n\n")
    }
}
