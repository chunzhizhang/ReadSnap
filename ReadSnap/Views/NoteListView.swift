//
//  NoteListView.swift
//  ReadSnap
//

import SwiftUI
import SwiftData
import UIKit
import ReadSnapKit

private enum SiteDocLang {
    case zh, ja, en
}

struct NoteListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Note.createdAt, order: .reverse) private var notes: [Note]

    @State private var isSelecting = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var showCompose = false
    @State private var showExport = false
    @State private var showTimeRange = false
    @State private var showClipSheet = false
    /// 等导出 sheet 完全关掉后再弹系统分享，避免叠层被吃掉
    @State private var pendingShareURLs: [URL] = []
    @State private var exportErrorMessage: String?
    @State private var path = NavigationPath()
    @State private var deepLinkToast: String?
    /// §5.9：同一段剪贴板只弹一次面板（保存/取消都算）
    @AppStorage("lastClipChangeCount") private var lastClipChangeCount = -1
    @State private var freshNoteID: UUID?
    @State private var clipToast: ClipToast?

    private struct ClipToast: Equatable {
        var message: String
        var undoNoteID: UUID?
    }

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

                        listFooter
                            .padding(.top, notes.isEmpty ? 36 : 28)
                            .padding(.bottom, isSelecting ? 120 : 36)
                    }
                }

                if isSelecting {
                    selectionBar
                        .padding(.horizontal, 18)
                        .padding(.bottom, 18)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if let clipToast {
                    clipToastBar(clipToast)
                        .padding(.horizontal, 18)
                        .padding(.bottom, isSelecting ? 88 : 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(for: UUID.self) { id in
                NoteDetailPager(initialID: id, notes: notes)
            }
            .sheet(isPresented: $showCompose) {
                ComposeSheet { showCompose = false }
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(AppTheme.sheetBackground)
            }
            .sheet(isPresented: $showClipSheet) {
                ClipboardQuickNoteSheet(
                    existingSourceTexts: Set(notes.compactMap(\.sourceText)),
                    onSave: saveClipboardNote,
                    onCancel: { showClipSheet = false }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(AppTheme.sheetBackground)
            }
            .sheet(isPresented: $showExport, onDismiss: presentPendingShareIfNeeded) {
                ExportSheet(
                    allNotes: notes,
                    selectedIDs: selectedIDs,
                    onCancel: { showExport = false },
                    onExport: handleExport
                )
                .presentationDetents([.height(260)])
                .presentationDragIndicator(.visible)
                .presentationBackground(AppTheme.sheetBackground)
            }
            .sheet(isPresented: $showTimeRange) {
                TimeRangeSheet(
                    allNotes: notes,
                    onPick: { _, ids in
                        selectedIDs = ids
                        showTimeRange = false
                    },
                    onCancel: { showTimeRange = false }
                )
                .presentationDetents([.height(340)])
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
            .overlay(alignment: .top) {
                if let deepLinkToast {
                    Text(deepLinkToast)
                        .font(AppTheme.sans(13))
                        .foregroundStyle(AppTheme.cream)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(AppTheme.ink.opacity(0.92))
                        .clipShape(Capsule())
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .onOpenURL(perform: handleDeepLink)
            .onAppear { evaluateClipboardGate() }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                evaluateClipboardGate()
            }
            .onChange(of: path.count) { _, count in
                if count == 0 { evaluateClipboardGate() }
            }
            .onChange(of: isSelecting) { _, selecting in
                if !selecting { evaluateClipboardGate() }
            }
            .onChange(of: showCompose) { _, open in
                if !open { evaluateClipboardGate() }
            }
            .onChange(of: showExport) { _, open in
                if !open { evaluateClipboardGate() }
            }
            .onChange(of: showTimeRange) { _, open in
                if !open { evaluateClipboardGate() }
            }
        }
        .preferredColorScheme(.light)
    }

    // MARK: - Clipboard gate (§5.9)

    /// 仅用 hasStrings + changeCount；真正读 string 在面板 onAppear
    private var canPresentClipSheet: Bool {
        !isSelecting
            && path.isEmpty
            && !showCompose
            && !showExport
            && !showTimeRange
            && !showClipSheet
    }

    private func evaluateClipboardGate() {
        guard canPresentClipSheet else { return }
        let board = UIPasteboard.general
        guard board.hasStrings else { return }
        let changeCount = board.changeCount
        guard changeCount != lastClipChangeCount else { return }
        // 开面板即消费 changeCount（保存或 × 都不再自动弹）
        lastClipChangeCount = changeCount
        showClipSheet = true
    }

    private func saveClipboardNote(
        _ source: String,
        _ title: String?,
        _ thought: String?,
        _ tag: String
    ) {
        let note = Note(
            title: title,
            sourceText: source,
            tags: [tag],
            source: "剪贴板"
        )
        if let thought, !thought.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            note.thoughts = [Thought(text: thought)]
        }
        modelContext.insert(note)
        try? modelContext.save()
        showClipSheet = false

        freshNoteID = note.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) {
            if freshNoteID == note.id { freshNoteID = nil }
        }

        let total = notes.contains(where: { $0.id == note.id }) ? notes.count : notes.count + 1
        let toast = ClipToast(
            message: String(localized: "clip.saved \(total)"),
            undoNoteID: note.id
        )
        withAnimation(.easeOut(duration: 0.22)) { clipToast = toast }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.2) {
            if clipToast?.undoNoteID == note.id {
                withAnimation { clipToast = nil }
            }
        }
    }

    private func undoClipboardNote(_ id: UUID) {
        if let note = notes.first(where: { $0.id == id }) {
            modelContext.delete(note)
            try? modelContext.save()
        }
        withAnimation {
            clipToast = ClipToast(message: String(localized: "clip.undone"), undoNoteID: nil)
            freshNoteID = nil
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { clipToast = nil }
        }
    }

    private func clipToastBar(_ toast: ClipToast) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(hex: 0x9FE1CB))
            Text(toast.message)
                .font(AppTheme.sans(13))
                .foregroundStyle(AppTheme.cream)
            Spacer(minLength: 0)
            if let id = toast.undoNoteID {
                Button(String(localized: "clip.undo")) {
                    undoClipboardNote(id)
                }
                .font(AppTheme.sans(13, weight: .medium))
                .foregroundStyle(Color(hex: 0xF2C879))
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(AppTheme.ink.opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var isAllSelected: Bool {
        !notes.isEmpty && selectedIDs.count == notes.count
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    /// 与 App 实际运行语言一致（系统偏好语言 ∩ App 已支持语言）
    private var siteDocLang: SiteDocLang {
        let matched = Bundle.main.preferredLocalizations.first ?? "en"
        if matched.hasPrefix("zh") { return .zh }
        if matched.hasPrefix("ja") { return .ja }
        return .en
    }

    private var privacyURL: URL {
        switch siteDocLang {
        case .zh: URL(string: "https://readsnap.dopabits.com/privacy")!
        case .ja: URL(string: "https://readsnap.dopabits.com/ja/privacy")!
        case .en: URL(string: "https://readsnap.dopabits.com/en/privacy")!
        }
    }

    private var supportURL: URL {
        switch siteDocLang {
        case .zh: URL(string: "https://readsnap.dopabits.com/support")!
        case .ja: URL(string: "https://readsnap.dopabits.com/ja/support")!
        case .en: URL(string: "https://readsnap.dopabits.com/en/support")!
        }
    }

    private var listFooter: some View {
        HStack(spacing: 6) {
            Text("ReadSnap v\(appVersion)")
            Text("·")
            Link("隐私政策", destination: privacyURL)
            Text("·")
            Link("技术支持", destination: supportURL)
        }
        .font(AppTheme.sans(12))
        .foregroundStyle(AppTheme.inkFaint)
        .tint(AppTheme.inkFaint)
        .frame(maxWidth: .infinity)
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
            Text(String(localized: "\(title) · \(count) 条"))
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
        NoteCardView(
            note: note,
            isSelecting: isSelecting,
            isSelected: selected,
            isFresh: note.id == freshNoteID
        )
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
            Text(selectedIDs.isEmpty
                   ? String(localized: "未选择笔记")
                   : String(localized: "已选 \(selectedIDs.count) 条"))
                .font(AppTheme.sans(13))
                .foregroundStyle(AppTheme.cream)
            Spacer()
            HStack(spacing: 10) {
                Button {
                    // 同一按钮：未全选→全选；已全选→一键清除
                    if isAllSelected {
                        selectedIDs.removeAll()
                    } else {
                        selectedIDs = Set(notes.map(\.id))
                    }
                } label: {
                    Text(isAllSelected ? "清除" : "全选")
                        .font(AppTheme.sans(13))
                        .foregroundStyle(AppTheme.cream)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(AppTheme.cream.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    showTimeRange = true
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
                .opacity(selectedIDs.isEmpty ? 0.45 : 1)
                .disabled(selectedIDs.isEmpty)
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
                showTimeRange = false
            }
        }
    }

    /// `readsnap://note/{uuid}` — V1.0 预留深链（v1.1 小组件会用）
    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "readsnap" else { return }
        let parts = url.pathComponents.filter { $0 != "/" }
        // readsnap://note/UUID 或 readsnap:///note/UUID
        let host = url.host
        var noteID: UUID?
        if host == "note", let first = parts.first {
            noteID = UUID(uuidString: first)
        } else if parts.count >= 2, parts[0] == "note" {
            noteID = UUID(uuidString: parts[1])
        }
        guard let noteID else { return }

        if notes.contains(where: { $0.id == noteID }) {
            path.append(noteID)
        } else {
            withAnimation {
                deepLinkToast = "这条书摘已被删除"
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                withAnimation { deepLinkToast = nil }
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
