//
//  NoteListView.swift
//  ReadSnap
//

import SwiftUI
import SwiftData
import ReadSnapKit

struct NoteListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Note.createdAt, order: .reverse) private var notes: [Note]

    @State private var isSelecting = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var showCompose = false
    @State private var showExport = false
    /// 等导出 sheet 完全关掉后再弹系统分享，避免叠层被吃掉
    @State private var pendingShareURLs: [URL] = []
    @State private var exportErrorMessage: String?
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .bottom) {
                AppTheme.listBackground.ignoresSafeArea()

                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        header
                            .padding(.horizontal, 22)
                            .padding(.top, 8)
                            .padding(.bottom, 6)

                        ForEach(monthGroups, id: \.key) { group in
                            Section {
                                ForEach(group.notes, id: \.id) { note in
                                    cardRow(note)
                                        .padding(.horizontal, 18)
                                        .padding(.vertical, 5)
                                }
                            } header: {
                                monthHeader(group.key, count: group.notes.count)
                            }
                        }

                        Color.clear.frame(height: isSelecting ? 120 : 40)
                    }
                }

                if isSelecting {
                    selectionBar
                        .padding(.horizontal, 18)
                        .padding(.bottom, 18)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(for: UUID.self) { id in
                if let note = notes.first(where: { $0.id == id }) {
                    NoteDetailView(note: note)
                }
            }
            .sheet(isPresented: $showCompose) {
                ComposeSheet { showCompose = false }
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(AppTheme.sheetBackground)
            }
            .sheet(isPresented: $showExport, onDismiss: presentPendingShareIfNeeded) {
                ExportSheet(
                    allNotes: notes,
                    selectedIDs: $selectedIDs,
                    onCancel: { showExport = false },
                    onExport: handleExport
                )
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(AppTheme.sheetBackground)
            }
            .alert("导出失败", isPresented: Binding(
                get: { exportErrorMessage != nil },
                set: { if !$0 { exportErrorMessage = nil } }
            )) {
                Button("好", role: .cancel) { exportErrorMessage = nil }
            } message: {
                Text(exportErrorMessage ?? "")
            }
        }
        .preferredColorScheme(.light)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("秒记书摘")
                    .font(AppTheme.sans(24, weight: .medium))
                    .foregroundStyle(AppTheme.ink)
                Text("ReadSnap · 共 \(notes.count) 条 · 全部本地保存")
                    .font(AppTheme.sans(12))
                    .foregroundStyle(AppTheme.inkMuted)
            }
            Spacer()
            HStack(spacing: 8) {
                Button {
                    showCompose = true
                } label: {
                    Text("＋")
                        .font(.system(size: 19, weight: .regular))
                        .foregroundStyle(AppTheme.inkSecondary)
                        .frame(width: 34, height: 34)
                        .background(Color.white)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(AppTheme.buttonBorder, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .opacity(isSelecting ? 0.35 : 1)
                .disabled(isSelecting)

                Button {
                    toggleSelect()
                } label: {
                    Text(isSelecting ? "完成" : "选择")
                        .font(AppTheme.sans(12))
                        .foregroundStyle(isSelecting ? AppTheme.cream : AppTheme.inkSecondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(isSelecting ? AppTheme.ink : Color.white)
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke(isSelecting ? AppTheme.ink : AppTheme.buttonBorder, lineWidth: 0.5)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 2)
        }
    }

    private func monthHeader(_ title: String, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(title) · \(count) 条")
                .font(AppTheme.sans(13, weight: .medium))
                .foregroundStyle(AppTheme.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, 22)
        .padding(.top, 24)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
        .background(AppTheme.listBackground.opacity(0.96))
    }

    // MARK: - Card

    @ViewBuilder
    private func cardRow(_ note: Note) -> some View {
        let selected = selectedIDs.contains(note.id)
        NoteCardView(note: note, isSelecting: isSelecting, isSelected: selected)
            .onTapGesture {
                if isSelecting {
                    togglePick(note.id)
                } else {
                    path.append(note.id)
                }
            }
            .onLongPressGesture {
                if !isSelecting {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isSelecting = true
                        selectedIDs = [note.id]
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: selected)
    }

    // MARK: - Selection bar

    private var selectionBar: some View {
        HStack {
            Text("已选 \(selectedIDs.count) 条")
                .font(AppTheme.sans(13))
                .foregroundStyle(AppTheme.cream)
            Spacer()
            HStack(spacing: 10) {
                Button {
                    selectedIDs = Set(notes.map(\.id))
                } label: {
                    Text("全选")
                        .font(AppTheme.sans(13))
                        .foregroundStyle(AppTheme.cream)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(AppTheme.cream.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    // 按时间：选中最近 7 天
                    let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
                    selectedIDs = Set(notes.filter { $0.createdAt >= cutoff }.map(\.id))
                } label: {
                    Text("按时间")
                        .font(AppTheme.sans(13))
                        .foregroundStyle(AppTheme.cream)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(AppTheme.cream.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    guard !selectedIDs.isEmpty else { return }
                    showExport = true
                } label: {
                    Text("导出")
                        .font(AppTheme.sans(13, weight: .medium))
                        .foregroundStyle(AppTheme.goldInk)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(AppTheme.cream)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(AppTheme.ink)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - Helpers

    private struct MonthGroup {
        let key: String
        let notes: [Note]
    }

    private var monthGroups: [MonthGroup] {
        let grouped = Dictionary(grouping: notes) {
            DateFormatters.monthHeader.string(from: $0.createdAt)
        }
        return grouped.keys.sorted { a, b in
            guard let da = grouped[a]?.first?.createdAt,
                  let db = grouped[b]?.first?.createdAt else { return a > b }
            return da > db
        }
        .map { MonthGroup(key: $0, notes: grouped[$0] ?? []) }
    }

    private func toggleSelect() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isSelecting.toggle()
            if !isSelecting {
                selectedIDs.removeAll()
                showExport = false
            }
        }
    }

    private func togglePick(_ id: UUID) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }

    private func handleExport(_ format: ExportFormat, _ exported: [Note]) {
        withAnimation {
            isSelecting = false
            selectedIDs.removeAll()
        }
        Task { @MainActor in
            do {
                let urls = try NoteExporter.exportFiles(format: format, notes: exported)
                for url in urls {
                    let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
                    let size = attrs[.size] as? NSNumber
                    print("[Export] ready \(url.lastPathComponent) bytes=\(size?.intValue ?? -1)")
                }
                pendingShareURLs = urls
                // 先关导出 sheet，在 onDismiss 里再弹系统分享
                showExport = false
            } catch {
                print("[Export] failed: \(error)")
                exportErrorMessage = error.localizedDescription
                showExport = false
            }
        }
    }

    private func presentPendingShareIfNeeded() {
        guard !pendingShareURLs.isEmpty else { return }
        let urls = pendingShareURLs
        pendingShareURLs = []
        // 等导出 sheet 动画结束，再用 UIKit 弹出系统分享（不要用 SwiftUI sheet 包 AVC）
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            SharePresenter.present(fileURLs: urls)
        }
    }
}

#Preview {
    NoteListView()
        .modelContainer(for: [Note.self, Thought.self], inMemory: true)
}
