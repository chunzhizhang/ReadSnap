//
//  TimeRangeSheet.swift
//  ReadSnap — §5.1「按时间」选择辅助：本月 / 近 7 天 / 全部（带条数）
//

import SwiftUI
import ReadSnapKit

enum TimeSelectRange: String, CaseIterable, Identifiable {
    case month
    case week
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .month: String(localized: "本月")
        case .week: String(localized: "最近 7 天")
        case .all: String(localized: "全部笔记")
        }
    }
}

struct TimeRangeSheet: View {
    let allNotes: [Note]
    var onPick: (TimeSelectRange, Set<UUID>) -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("按时间范围选择")
                .font(AppTheme.sans(15, weight: .medium))
                .foregroundStyle(AppTheme.ink)
                .padding(.bottom, 6)

            Text("选中后自动勾选该范围内的笔记，可以再手动加减")
                .font(AppTheme.sans(12))
                .foregroundStyle(AppTheme.inkMuted)
                .padding(.bottom, 16)

            VStack(spacing: 8) {
                ForEach(TimeSelectRange.allCases) { range in
                    let ids = matchingIDs(range)
                    Button {
                        onPick(range, ids)
                    } label: {
                        HStack {
                            Text(range.title)
                                .font(AppTheme.sans(14))
                                .foregroundStyle(AppTheme.ink)
                            Spacer()
                            Text("\(ids.count) 条")
                                .font(AppTheme.sans(13))
                                .foregroundStyle(AppTheme.inkMuted)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(AppTheme.buttonBorder, lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Button(action: onCancel) {
                Text("取消")
                    .font(AppTheme.sans(15))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(AppTheme.inkSecondary)
            }
            .buttonStyle(.plain)
            .padding(.top, 10)
        }
        .padding(.horizontal, 22)
        .padding(.top, 22)
        .padding(.bottom, 28)
        .background(AppTheme.sheetBackground)
    }

    private func matchingIDs(_ range: TimeSelectRange) -> Set<UUID> {
        let cal = Calendar.current
        let now = Date()
        return Set(allNotes.filter { note in
            switch range {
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
