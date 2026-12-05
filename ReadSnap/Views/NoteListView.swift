//
//  NoteListView.swift
//  ReadSnap
//

import SwiftUI
import SwiftData
import UIKit
import ReadSnapKit
import ReadSnapShareSupport

private enum SiteDocLang {
    case zh, ja, en
}

struct NoteListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(LicenseStore.self) private var license
    @Query(sort: \Note.createdAt, order: .reverse) private var notes: [Note]

    @State private var isSelecting = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var showCompose = false
    @State private var showExport = false
    @State private var showTimeRange = false
    @State private var showPaywall = false
    @State private var paywallHeight: CGFloat = 390
    @State private var showLicenseStatus = false
    @State private var showMoreApps = false
    @State private var paywallReason: PaywallReason?
    /// Broadcast 产物交给仍打开的收集页，作为长图附件
    @State private var incomingBroadcastURL: URL?
    /// 等导出 sheet 完全关掉后再弹系统分享，避免叠层被吃掉
    @State private var pendingShareURLs: [URL] = []
    @State private var exportErrorMessage: String?
    @State private var path = NavigationPath()
    @State private var deepLinkToast: String?

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .bottom) {
                AppTheme.listBackground.ignoresSafeArea()

                ScrollView {
                    LazyVStack(spacing: 0) {
                        header
                            .padding(.horizontal, 22)
                            .padding(.top, 8)
                            .padding(.bottom, 6)

                        // premium：不渲染横幅，标题区直接接到月份分组
                        if license.status != .premium {
                            LicenseBanner(
                                status: license.status,
                                remainingTrialDays: license.remainingTrialDays,
                                noteCount: countableNoteCount,
                                freeLimit: license.freeNoteLimit,
                                onUpgrade: { openPaywall(nil) }
                            )
                        }

                        ForEach(monthGroups, id: \.key) { group in
                            monthHeader(group.key, count: group.notes.count)
                            ForEach(group.notes, id: \.persistentModelID) { note in
                                if note.isBoundToContext {
                                    cardRow(note)
                                        .padding(.horizontal, 18)
                                        .padding(.vertical, 5)
                                }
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
            }
            .navigationBarHidden(true)
            .navigationDestination(for: UUID.self) { id in
                NoteDetailPager(initialID: id, notes: notes)
            }
            .fullScreenCover(isPresented: $showCompose) {
                ComposeSheet(
                    onDismiss: {
                        showCompose = false
                        incomingBroadcastURL = nil
                    },
                    onFreeLimitReached: { openPaywall(.freeLimit) },
                    onScreenRecPaywall: { openPaywall(.screenRec) },
                    incomingBroadcastURL: $incomingBroadcastURL
                )
                .environment(license)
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
            .sheet(isPresented: $showPaywall) {
                PaywallSheet(
                    reason: paywallReason,
                    license: license,
                    onClose: { showPaywall = false },
                    fittedHeight: $paywallHeight
                )
                .presentationDetents([.height(paywallHeight)])
                .presentationDragIndicator(.visible)
                .presentationBackground(AppTheme.premiumPaper)
            }
            .sheet(isPresented: $showLicenseStatus) {
                LicenseStatusSheet(
                    license: license,
                    onClose: { showLicenseStatus = false }
                )
                .presentationDetents([.large, .medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(AppTheme.premiumPaper)
            }
            .sheet(isPresented: $showMoreApps) {
                MoreAppsSheet(
                    privacyURL: privacyURL,
                    supportURL: supportURL,
                    onClose: { showMoreApps = false }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(AppTheme.premiumPaper)
            }
            .alert("导出失败", isPresented: Binding(
                get: { exportErrorMessage != nil },
                set: { if !$0 { exportErrorMessage = nil } }
            )) {
                Button("好", role: .cancel) { exportErrorMessage = nil }
            } message: {
                Text(exportErrorMessage ?? "")
            }
            .alert("license.error.title", isPresented: Binding(
                get: { license.lastErrorMessage != nil },
                set: { if !$0 { license.clearError() } }
            )) {
                Button("好", role: .cancel) { license.clearError() }
            } message: {
                Text(license.lastErrorMessage ?? "")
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
                } else if let toast = license.toastMessage {
                    Text(toast)
                        .font(AppTheme.sans(13))
                        .foregroundStyle(AppTheme.cream)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(AppTheme.ink.opacity(0.92))
                        .clipShape(Capsule())
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .onAppear {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                                license.clearToast()
                            }
                        }
                }
            }
            .onOpenURL(perform: handleDeepLink)
            .onAppear {
                syncNoteCount()
                presentPendingPaywallIfNeeded()
                presentBroadcastResultIfNeeded()
            }
            .onReceive(NotificationCenter.default.publisher(for: .readSnapBroadcastFinished)) { _ in
                presentBroadcastResultIfNeeded()
            }
            .onChange(of: notes.count) { _, _ in
                syncNoteCount()
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                // App 侧 drainInbox 可能刚因条数门控写入 pending
                // 录屏刚停时扩展可能仍在 finish/写 PNG，多探几次避免错过结果
                presentPendingPaywallIfNeeded()
                syncNoteCount()
                presentBroadcastResultIfNeeded()
                for delay in [0.45, 1.2, 2.5] as [Double] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                        presentBroadcastResultIfNeeded()
                    }
                }
            }
        }
        .preferredColorScheme(.light)
    }

    private var countableNoteCount: Int {
        notes.filter { !$0.isTutorial }.count
    }

    private var isAllSelected: Bool {
        !notes.isEmpty && selectedIDs.count == notes.count
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    /// 与 App 界面语言一致：仅中 / 英 / 日，其余回落英文
    private var siteDocLang: SiteDocLang {
        switch L10n.language {
        case .zh: return .zh
        case .ja: return .ja
        case .en: return .en
        }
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
        // 方案 A：上行冷链接下沉，下行金棕热链接独占一行
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Link("隐私政策", destination: privacyURL)
                Text("·")
                Link("技术支持", destination: supportURL)
                Text("·")
                Text("v\(appVersion)")
            }
            .font(AppTheme.sans(12))
            .foregroundStyle(AppTheme.inkFaint)
            .tint(AppTheme.inkFaint)

            HStack(spacing: 10) {
                if license.status == .premium {
                    Button("license.footer.unlocked") {
                        showLicenseStatus = true
                    }
                    .buttonStyle(.plain)
                } else {
                    Button("legal.restore") {
                        Task { await license.restore() }
                    }
                    .buttonStyle(.plain)
                }
                Text("·")
                    .foregroundStyle(AppTheme.inkFaint)
                Button("moreApps.footer") {
                    showMoreApps = true
                }
                .buttonStyle(.plain)
            }
            .font(AppTheme.sans(13, weight: .medium))
            .foregroundStyle(AppTheme.premiumGold)
            .tint(AppTheme.premiumGold)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("秒记书摘")
                    .font(AppTheme.sans(24, weight: .medium))
                    .foregroundStyle(AppTheme.ink)
                Text("共 \(notes.count) 条 · 全部本地保存")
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

    /// 月份分区头：固定在该月笔记起始处（随列表滚动，不吸顶）
    private func monthHeader(_ title: String, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(AppTheme.sans(13, weight: .medium))
                .foregroundStyle(AppTheme.inkSecondary)
            Spacer(minLength: 8)
            Text(String(localized: "list.monthCount \(count)"))
                .font(AppTheme.sans(11))
                .foregroundStyle(AppTheme.inkFaint)
        }
        .padding(.horizontal, 22)
        .padding(.top, 24)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Card

    @ViewBuilder
    private func cardRow(_ note: Note) -> some View {
        let selected = selectedIDs.contains(note.id)
        NoteCardView(
            note: note,
            isSelecting: isSelecting,
            isSelected: selected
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
                    guard license.canBatchExport else {
                        openPaywall(.export)
                        return
                    }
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
        let live = notes.filter(\.isBoundToContext)
        let grouped = Dictionary(grouping: live) {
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

    private func openPaywall(_ reason: PaywallReason?) {
        paywallReason = reason
        showPaywall = true
    }

    private func presentBroadcastResultIfNeeded() {
        if let pending = BroadcastInbox.peekPending() {
            // ComposeSheet 消费 PNG 附件化后再 clear；失败也可重试
            incomingBroadcastURL = pending.absoluteURL
            if !showCompose {
                showCompose = true
            }
            return
        }
        // 扩展 finish 失败时只有 lastError：打开收集页并提示，避免用户以为还在转
        if let err = BroadcastInbox.lastErrorMessage(), !err.isEmpty {
            BroadcastInbox.clearLastError()
            if !showCompose {
                showCompose = true
            }
            // 延后一点，等 ComposeSheet 上屏再靠 toast；此处用 license toast 通道不合适，写入 incoming 空 URL 无意义
            // 用 deepLinkToast 短暂提示
            deepLinkToast = err
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                if deepLinkToast == err { deepLinkToast = nil }
            }
        }
    }

    private func presentPendingPaywallIfNeeded() {
        guard let pending = LicenseGate.consumePendingPaywall() else { return }
        openPaywall(pending)
    }

    private func syncNoteCount() {
        license.updateCachedNoteCount(countableNoteCount)
    }

    private func handleExport(_ format: ExportFormat, _ exported: [Note]) {
        guard license.canBatchExport else {
            showExport = false
            openPaywall(.export)
            return
        }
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
        .environment(LicenseStore.shared)
        .modelContainer(for: [Note.self, Thought.self], inMemory: true)
}
