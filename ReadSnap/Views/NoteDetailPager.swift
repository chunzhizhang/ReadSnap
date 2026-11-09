//
//  NoteDetailPager.swift
//  ReadSnap — 详情页容器：左右滑切上一篇/下一篇（左缘仍留给系统返回）
//

import SwiftUI
import SwiftData
import ReadSnapKit

/// 列表顺序与 `@Query` 一致（新→旧）。左滑更旧一篇，右滑更新一篇。
struct NoteDetailPager: View {
    let notes: [Note]
    @State private var currentID: UUID
    @Environment(\.dismiss) private var dismiss

    init(initialID: UUID, notes: [Note]) {
        self.notes = notes
        _currentID = State(initialValue: initialID)
    }

    private var currentIndex: Int? {
        notes.firstIndex(where: { $0.id == currentID })
    }

    var body: some View {
        Group {
            if let note = notes.first(where: { $0.id == currentID }) {
                NoteDetailView(
                    note: note,
                    pageSwipeEnabled: true,
                    onSwipeToPrevious: goToPrevious,
                    onSwipeToNext: goToNext
                )
                .id(currentID)
            } else {
                Color.clear
                    .onAppear { dismiss() }
            }
        }
        .onChange(of: notes.count) { _, _ in
            // 当前笔记被删：落到剩余第一条，否则退出
            guard notes.contains(where: { $0.id == currentID }) else {
                if let first = notes.first {
                    currentID = first.id
                } else {
                    dismiss()
                }
                return
            }
        }
    }

    /// 右滑 → 上一篇（列表中更新的一条，index - 1）
    private func goToPrevious() {
        guard let idx = currentIndex, idx > 0 else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        withAnimation(.easeInOut(duration: 0.2)) {
            currentID = notes[idx - 1].id
        }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    /// 左滑 → 下一篇（列表中更旧的一条，index + 1）
    private func goToNext() {
        guard let idx = currentIndex, idx + 1 < notes.count else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        withAnimation(.easeInOut(duration: 0.2)) {
            currentID = notes[idx + 1].id
        }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }
}
