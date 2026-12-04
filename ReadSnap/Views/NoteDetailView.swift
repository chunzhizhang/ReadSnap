//
//  NoteDetailView.swift
//  ReadSnap — 对齐 DEV-SPEC §5.3 / 原型详情页
//

import SwiftUI
import SwiftData
import UIKit
import ReadSnapKit

struct NoteDetailView: View {
    @Bindable var note: Note
    /// 由 NoteDetailPager 打开时开启；预览等场景关闭
    var pageSwipeEnabled: Bool = false
    var onSwipeToPrevious: (() -> Void)? = nil
    var onSwipeToNext: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var showShotFullscreen = false
    @State private var showMoreMenu = false
    @State private var showTagEditor = false
    @State private var isComposing = false
    @State private var composerDraft = ""
    @State private var editingThoughtID: UUID?
    @State private var editDraft = ""
    @State private var isEditingTitle = false
    @State private var titleDraft = ""
    @State private var ocrExpanded = false
    @State private var isExtractingOCR = false
    @FocusState private var ocrFocused: Bool
    @FocusState private var composerFocused: Bool
    @FocusState private var editingFocused: Bool
    @FocusState private var titleFocused: Bool

    /// 左缘留给系统返回，起手太靠左不触发切篇
    private let pageSwipeEdgePadding: CGFloat = 36
    /// 水平位移阈值；过小易误触竖滚，过大则手感迟钝
    private let pageSwipeMinDistance: CGFloat = 56

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    topBar
                    tagsRow
                        .padding(.top, 14)

                    if note.hasExplicitTitle || isEditingTitle {
                        titleBlock
                            .padding(.top, 16)
                    }

                    sourceBlock
                        .padding(.top, 16)

                    thoughtsDivider
                        .padding(.top, 24)
                        .padding(.horizontal, 4)

                    thoughtsHeader
                        .padding(.top, 16)
                        .padding(.bottom, 8)

                    thoughtsSection

                    if isComposing {
                        composerBox
                            .id("composer")
                            .padding(.top, 6)
                    }

                    Color.clear.frame(height: 24)
                }
                .padding(.horizontal, 22)
            }
            .scrollDismissesKeyboard(.interactively)
            .simultaneousGesture(pageSwipeGesture)
            .background(AppTheme.detailBackground.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                // 编辑/撰写时收起吸底条，把空间让给编辑框；保留 12pt 距键盘
                if isEditingOrComposing {
                    Color.clear.frame(height: 12)
                } else {
                    bottomBar
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") {
                        dismissKeyboardEditing()
                    }
                    .font(AppTheme.sans(15, weight: .medium))
                }
            }
            .onChange(of: isComposing) { _, on in
                if on {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                        withAnimation {
                            proxy.scrollTo("composer", anchor: .center)
                        }
                        composerFocused = true
                    }
                }
            }
            .onChange(of: editingThoughtID) { _, id in
                if let id {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                        withAnimation {
                            proxy.scrollTo(id, anchor: .center)
                        }
                        editingFocused = true
                    }
                }
            }
            // 失焦即保存（键盘工具栏「完成」或点空白收起键盘）
            .onChange(of: editingFocused) { _, focused in
                if !focused, editingThoughtID != nil {
                    commitCurrentEditIfNeeded()
                }
            }
            .onChange(of: titleFocused) { _, focused in
                if !focused, isEditingTitle {
                    commitTitleEditIfNeeded()
                }
            }
            .onAppear { scrubExistingOCRIfNeeded() }
            .onChange(of: ocrFocused) { _, focused in
                if focused {
                    ocrExpanded = true
                } else {
                    try? modelContext.save()
                }
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        // 隐藏系统导航栏后补回左缘右滑返回
        .background(InteractivePopGestureEnabler())
        .fullScreenCover(isPresented: $showShotFullscreen) {
            NoteImageViewer(
                images: noteViewerImages,
                onExtractedText: { text in
                    applyExtractedOCR(text)
                },
                onClose: { showShotFullscreen = false }
            )
        }
        .sheet(isPresented: $showTagEditor) {
            TagEditorSheet(note: note) {
                showTagEditor = false
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(AppTheme.sheetBackground)
        }
        .overlay {
            if showMoreMenu {
                GeometryReader { geo in
                    ZStack(alignment: .topTrailing) {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                withAnimation(.easeOut(duration: 0.15)) {
                                    showMoreMenu = false
                                }
                            }

                        moreMenuPanel
                            .padding(.top, geo.safeAreaInsets.top + 8 + 34 + 6)
                            .padding(.trailing, 22)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .ignoresSafeArea()
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.light)
    }

    private var moreMenuPanel: some View {
        VStack(spacing: 0) {
            moreMenuButton("分享卡片") {
                showMoreMenu = false
                prepareShare(format: .image)
            }
            Rectangle()
                .fill(AppTheme.cardBorder)
                .frame(height: 0.5)
            moreMenuButton("导出本条") {
                showMoreMenu = false
                prepareShare(format: .markdown)
            }
            Rectangle()
                .fill(AppTheme.cardBorder)
                .frame(height: 0.5)
            moreMenuButton("删除", destructive: true) {
                showMoreMenu = false
                modelContext.delete(note)
                try? modelContext.save()
                dismiss()
            }
        }
        .frame(width: 148)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AppTheme.goldSoft, lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(0.1), radius: 10, y: 4)
    }

    private func moreMenuButton(_ title: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(AppTheme.sans(15))
                .foregroundStyle(destructive ? Color.red.opacity(0.9) : AppTheme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 中间区域左右滑切篇；编辑中/键盘弹出时关闭，避免误触
    private var pageSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .local)
            .onEnded { value in
                guard pageSwipeEnabled else { return }
                guard canAcceptPageSwipe else { return }
                guard value.startLocation.x > pageSwipeEdgePadding else { return }

                let dx = value.translation.width
                let dy = value.translation.height
                // 必须明显偏水平，避免和竖向滚动抢手势
                guard abs(dx) >= pageSwipeMinDistance, abs(dx) > abs(dy) * 1.5 else { return }

                if dx < 0 {
                    onSwipeToNext?()
                } else {
                    onSwipeToPrevious?()
                }
            }
    }

    private var canAcceptPageSwipe: Bool {
        !isEditingOrComposing
            && !ocrFocused
            && !titleFocused
            && !isEditingTitle
            && !showMoreMenu
            && !showShotFullscreen
            && !showTagEditor
    }

    // MARK: - Top

    private var topBar: some View {
        HStack(alignment: .center) {
            Button {
                commitTitleEditIfNeeded()
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AppTheme.goldInk)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.6))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(AppTheme.goldSoft, lineWidth: 0.5))
            }
            .buttonStyle(.plain)

            Spacer()

            HStack(spacing: 10) {
                Text(DateFormatters.noteCard.string(from: note.createdAt))
                    .font(AppTheme.sans(11))
                    .foregroundStyle(AppTheme.goldMuted)

                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        showMoreMenu.toggle()
                    }
                } label: {
                    Text("⋯")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(AppTheme.goldInk)
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.6))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(AppTheme.goldSoft, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 8)
    }

    /// v7.3：可点标签 → 编辑器；来源 / 截图只读；末尾常驻「＋ 标签」
    private var tagsRow: some View {
        ChipFlowLayout(spacing: 6) {
            ForEach(note.userTags, id: \.self) { tag in
                Button {
                    showTagEditor = true
                } label: {
                    Text("#\(L10n.displayTag(tag))")
                        .font(AppTheme.sans(12))
                        .foregroundStyle(AppTheme.chipInk)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(AppTheme.detailChipFill, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            if let src = note.displaySourceName, src != "截图" {
                Text("# \(String(localized: "list.from \(L10n.displayTag(src))"))")
                    .font(AppTheme.sans(12))
                    .foregroundStyle(AppTheme.inkSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(AppTheme.chipGrayFill, in: Capsule())
            }

            // 与扩展面板一致：截图笔记常驻只读 #截图
            if note.isScreenshot {
                Text("#\(L10n.displayTag("截图"))")
                    .font(AppTheme.sans(12))
                    .foregroundStyle(AppTheme.inkSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(AppTheme.chipGrayFill, in: Capsule())
            }

            Button {
                showTagEditor = true
            } label: {
                Text("detail.tagAdd")
                    .font(AppTheme.sans(12))
                    .foregroundStyle(Color(hex: 0xA98A2E))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .overlay(
                        Capsule()
                            .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(Color(hex: 0xC9B88C))
                    )
            }
            .buttonStyle(.plain)
        }
    }

    /// §5.3：字多则略缩字号，不截断存储
    private var detailTitleSize: CGFloat {
        let count = note.displayTitle.count
        if count >= 49 { return 17 }
        if count >= 25 { return 18 }
        return 20
    }

    private var titleBlock: some View {
        Group {
            if isEditingTitle {
                TextField("标题", text: $titleDraft)
                    .font(AppTheme.sans(detailTitleSize))
                    .fontWeight(.semibold)
                    .foregroundStyle(AppTheme.ink)
                    .focused($titleFocused)
                    .onSubmit { commitTitleEditIfNeeded() }
            } else {
                Text(note.displayTitle.isEmpty ? String(localized: "纯图片") : note.displayTitle)
                    .font(AppTheme.sans(detailTitleSize))
                    // 与 font(weight:) 拆开写：多行 Text 时单独 weight 参数容易丢加粗
                    .fontWeight(.semibold)
                    .foregroundStyle(note.displayTitle.isEmpty ? AppTheme.inkFaint : AppTheme.ink)
                    .lineSpacing(6)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // 热区跟整行走，避免只点在字形上；右侧空白否则会点穿到下方截图
                    .contentShape(Rectangle())
                    .onTapGesture {
                        titleDraft = note.title ?? ""
                        isEditingTitle = true
                        titleFocused = true
                    }
            }
        }
    }

    private func commitTitleEditIfNeeded() {
        guard isEditingTitle else { return }
        let trimmed = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        note.title = trimmed.isEmpty ? nil : trimmed
        try? modelContext.save()
        isEditingTitle = false
        titleFocused = false
    }

    // MARK: - Source

    private var sourceBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("原 文")
                .font(AppTheme.sans(11))
                .foregroundStyle(AppTheme.goldMuted)
                .tracking(2)
                .padding(.bottom, 10)

            if note.isScreenshot {
                ScreenshotPreview(note: note)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard !noteViewerImages.isEmpty else { return }
                        showShotFullscreen = true
                    }

                Text("detail.image.tapHint")
                    .font(AppTheme.sans(11))
                    .foregroundStyle(AppTheme.inkMuted)
                    .padding(.top, 6)

                if let text = note.sourceText, !text.isEmpty {
                    Text("OCR · 识别文字，点击可编辑")
                        .font(AppTheme.sans(10))
                        .foregroundStyle(AppTheme.goldMuted)
                        .padding(.top, 16)

                    ocrBody(text: text)
                        .padding(.top, 8)
                } else {
                    pendingOCRRow
                        .padding(.top, 12)
                }
            } else {
                TextField("", text: Binding(
                    get: { note.sourceText ?? "" },
                    set: { note.sourceText = $0 }
                ), axis: .vertical)
                .font(AppTheme.serif(17))
                .foregroundStyle(AppTheme.sourceText)
                .lineSpacing(6)
                .focused($ocrFocused)
            }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.sourceBlockBackground)
        .clipShape(UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 12,
            topTrailingRadius: 12,
            style: .continuous
        ))
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(AppTheme.gold)
                .frame(width: 2.5)
        }
    }

    @ViewBuilder
    private func ocrBody(text: String) -> some View {
        let shouldCollapse = text.count > 100 && !ocrExpanded && !ocrFocused

        VStack(alignment: .leading, spacing: 8) {
            if shouldCollapse {
                ZStack(alignment: .bottom) {
                    Text(text)
                        .font(AppTheme.serif(17.5))
                        .foregroundStyle(AppTheme.sourceText)
                        .lineSpacing(6)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation { ocrExpanded = true }
                        }

                    LinearGradient(
                        colors: [
                            AppTheme.sourceBlockBackground.opacity(0),
                            AppTheme.sourceBlockBackground.opacity(0.95),
                            AppTheme.sourceBlockBackground
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 40)
                    .allowsHitTesting(false)
                }
            } else {
                TextField("", text: ocrTextBinding, axis: .vertical)
                .font(AppTheme.serif(17.5))
                .foregroundStyle(AppTheme.sourceText)
                .lineSpacing(6)
                .focused($ocrFocused)
            }

            if text.count > 100 {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if ocrExpanded {
                            ocrFocused = false
                            ocrExpanded = false
                        } else {
                            ocrExpanded = true
                        }
                    }
                } label: {
                    Text(ocrExpanded || ocrFocused ? "收起原文" : "展开全文")
                        .font(AppTheme.sans(12, weight: .medium))
                        .foregroundStyle(AppTheme.chipInk)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// 清空 OCR 文本即回到「未提取」态（v7.15）
    private var ocrTextBinding: Binding<String> {
        Binding(
            get: { note.sourceText ?? "" },
            set: { newValue in
                let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                note.sourceText = trimmed.isEmpty ? nil : newValue
            }
        )
    }

    private var pendingOCRRow: some View {
        Button {
            guard !isExtractingOCR else { return }
            Task { await extractOCRFromNoteImages() }
        } label: {
            HStack(spacing: 8) {
                Text("detail.ocr.pendingTag")
                    .font(AppTheme.sans(10, weight: .medium))
                    .foregroundStyle(Color(hex: 0x8A8375))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(hex: 0xEFE8D2))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                if isExtractingOCR {
                    ProgressView()
                        .controlSize(.mini)
                    Text("detail.ocr.extracting")
                        .font(AppTheme.sans(10))
                        .foregroundStyle(AppTheme.goldMuted)
                } else {
                    Text("detail.ocr.pendingHint")
                        .font(AppTheme.sans(10))
                        .foregroundStyle(AppTheme.goldMuted)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isExtractingOCR || noteViewerImages.isEmpty)
    }

    private func scrubExistingOCRIfNeeded() {
        guard let raw = note.sourceText, raw.looksLikeDirtyOCR else { return }
        let cleaned = raw.cleanOCRText()
        guard cleaned != raw else { return }
        note.sourceText = cleaned.isEmpty ? nil : cleaned
        note.tags.removeAll { ["未命名", "未命名截图", "未命名摘录"].contains($0) }
        try? modelContext.save()
    }

    /// 详情查看器使用的全部图片附件（按 images 顺序）
    private var noteViewerImages: [UIImage] {
        let paths: [String] = {
            if !note.images.isEmpty { return note.images }
            if let one = note.primaryImagePath { return [one] }
            return []
        }()
        return paths.compactMap { ImageStore.load(relativePath: $0) }
    }

    /// 详情页「未提取 · 点击提取」：对本条全部图片跑 Vision，写入 sourceText
    @MainActor
    private func extractOCRFromNoteImages() async {
        let images = noteViewerImages
        guard !images.isEmpty else { return }
        isExtractingOCR = true
        defer { isExtractingOCR = false }

        var chunks: [String] = []
        for image in images {
            if let text = try? await OCRService.recognize(image: image) {
                let cleaned = text.cleanOCRText()
                if !cleaned.isEmpty { chunks.append(cleaned) }
            }
        }
        let merged = chunks.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !merged.isEmpty else { return }
        note.sourceText = merged
        ocrExpanded = true
        try? modelContext.save()
    }

    /// 查看器「提取文字」：写入本条笔记原文，不新建笔记、不占条数
    private func applyExtractedOCR(_ text: String) {
        let cleaned = text.cleanOCRText()
        guard !cleaned.isEmpty else { return }
        let existing = note.sourceText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if existing.isEmpty {
            note.sourceText = cleaned
        } else if !existing.contains(cleaned) {
            note.sourceText = existing + "\n\n" + cleaned
        }
        try? modelContext.save()
    }

    /// 键盘工具栏「完成」：按当前编辑目标收起并提交；原文区必须绑了 `$ocrFocused` 才会真正失焦
    private func dismissKeyboardEditing() {
        if editingThoughtID != nil {
            commitCurrentEditIfNeeded()
        } else if isComposing {
            submitComposer()
        } else if isEditingTitle {
            commitTitleEditIfNeeded()
        } else {
            ocrFocused = false
            try? modelContext.save()
        }
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil, from: nil, for: nil
        )
    }

    private func prepareShare(format: ExportFormat) {
        Task { @MainActor in
            do {
                let urls = try NoteExporter.exportFiles(format: format, notes: [note])
                SharePresenter.present(fileURLs: urls)
            } catch {
                print("[Export] detail share failed: \(error)")
            }
        }
    }

    // MARK: - Thoughts

    private var thoughtsDivider: some View {
        HStack(spacing: 12) {
            dashedLine
            Image(systemName: "lightbulb")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(AppTheme.dividerGold)
            dashedLine
        }
    }

    private var dashedLine: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: 0, y: size.height / 2))
            path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            context.stroke(
                path,
                with: .color(AppTheme.goldSoft),
                style: StrokeStyle(lineWidth: 1, dash: [4, 3])
            )
        }
        .frame(height: 1)
        .frame(maxWidth: .infinity)
    }

    private var thoughtsHeader: some View {
        let count = note.thoughts.count
        let title = count > 0
            ? String(localized: "我 的 想 法 · \(count)")
            : String(localized: "我 的 想 法")
        return Text(title)
            .font(AppTheme.sans(11))
            .foregroundStyle(AppTheme.goldMuted)
            .tracking(2)
    }

    @ViewBuilder
    private var thoughtsSection: some View {
        let items = note.sortedThoughts
        if items.isEmpty && !isComposing {
            Text("detail.noThought")
                .font(AppTheme.sans(13))
                .foregroundStyle(AppTheme.goldMuted)
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
        } else {
            ForEach(items, id: \.id) { thought in
                ThoughtRow(
                    thought: thought,
                    isEditing: editingThoughtID == thought.id,
                    isDimmed: isComposing || (editingThoughtID != nil && editingThoughtID != thought.id),
                    editDraft: $editDraft,
                    editingFocused: $editingFocused,
                    onBeginEdit: {
                        commitCurrentEditIfNeeded()
                        closeComposer()
                        editingThoughtID = thought.id
                        editDraft = thought.text
                    }
                )
                .id(thought.id)
            }
        }
    }

    private var isEditingOrComposing: Bool {
        editingThoughtID != nil || isComposing
    }

    private var composerBox: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("新想法")
                    .font(AppTheme.sans(11))
                    .foregroundStyle(AppTheme.goldMuted)
                Spacer(minLength: 8)
                Text("\(composerDraft.count)")
                    .font(AppTheme.sans(11).monospacedDigit())
                    .foregroundStyle(AppTheme.inkFaint)
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $composerDraft)
                    .font(AppTheme.sans(16))
                    .lineSpacing(12)
                    .foregroundStyle(AppTheme.thoughtText)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 88, maxHeight: 180)
                    .focused($composerFocused)

                if composerDraft.isEmpty {
                    Text("写下此刻的想法…可用键盘麦克风听写")
                        .font(AppTheme.sans(16))
                        .foregroundStyle(AppTheme.inkFaint)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }

                if composerDraft.count > 90 {
                    VStack {
                        Spacer(minLength: 0)
                        LinearGradient(
                            colors: [Color.white.opacity(0), Color.white],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 28)
                        .allowsHitTesting(false)
                    }
                }
            }

            HStack {
                Spacer()
                Button("取消") { closeComposer() }
                    .font(AppTheme.sans(13))
                    .foregroundStyle(AppTheme.inkMuted)

                Button(action: submitComposer) {
                    Text("完成")
                        .font(AppTheme.sans(14, weight: .medium))
                        .foregroundStyle(AppTheme.cream)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(AppTheme.ink)
                        .clipShape(Capsule())
                        .opacity(composerDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.35 : 1)
                }
                .buttonStyle(.plain)
                .disabled(composerDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(AppTheme.goldSoft, lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(0.06), radius: 10, y: 3)
    }

    /// §5.3：safeAreaInset 吸底，禁止 ZStack overlay；上方纸色渐隐避免硬切
    private var bottomBar: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [AppTheme.detailBackground.opacity(0), AppTheme.detailBackground],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 28)
            .allowsHitTesting(false)

            Button {
                commitCurrentEditIfNeeded()
                composerDraft = ""
                withAnimation(.easeInOut(duration: 0.15)) {
                    isComposing = true
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .semibold))
                    Text("新增想法")
                        .font(AppTheme.sans(14))
                }
                .foregroundStyle(AppTheme.chipInk)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Color(hex: 0xFFFDF7).opacity(0.94))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(AppTheme.goldSoft, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
            .background(AppTheme.detailBackground.ignoresSafeArea(edges: .bottom))
        }
    }

    // MARK: - Actions

    private func submitComposer() {
        let v = composerDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        note.thoughts.append(Thought(text: v))
        try? modelContext.save()
        closeComposer()
    }

    private func closeComposer() {
        isComposing = false
        composerDraft = ""
        composerFocused = false
    }

    private func commitEdit(of thought: Thought) {
        let v = editDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !v.isEmpty {
            thought.text = v
            try? modelContext.save()
        }
        editingThoughtID = nil
        editDraft = ""
        editingFocused = false
    }

    private func commitCurrentEditIfNeeded() {
        guard let id = editingThoughtID,
              let thought = note.thoughts.first(where: { $0.id == id }) else { return }
        commitEdit(of: thought)
    }
}

// MARK: - Thought row

private struct ThoughtRow: View {
    @Bindable var thought: Thought
    var isEditing: Bool
    var isDimmed: Bool
    @Binding var editDraft: String
    var editingFocused: FocusState<Bool>.Binding
    var onBeginEdit: () -> Void

    var body: some View {
        Group {
            if isEditing {
                editorCard
            } else {
                readingRow
            }
        }
        .opacity(isDimmed ? 0.42 : 1)
        .animation(.easeInOut(duration: 0.18), value: isDimmed)
        .animation(.easeInOut(duration: 0.18), value: isEditing)
        .padding(.bottom, 6)
    }

    /// 阅读态：左侧图标 + 14pt 正文（保持列表密度）
    private var readingRow: some View {
        HStack(alignment: .top, spacing: 10) {
            kindBadge
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 6) {
                Text(thought.text)
                    .font(AppTheme.sans(14))
                    .foregroundStyle(AppTheme.thoughtText)
                    .lineSpacing(14 * 0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onBeginEdit)

                HStack {
                    Text(sourceLabel)
                        .font(AppTheme.sans(10))
                        .foregroundStyle(AppTheme.goldMuted)
                    Spacer()
                    Text("点击编辑")
                        .font(AppTheme.sans(10))
                        .foregroundStyle(AppTheme.dividerGold)
                        .opacity(0.7)
                        .onTapGesture(perform: onBeginEdit)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    /// 编辑态：整宽白卡片；保存靠键盘工具栏「完成」或失焦，卡片内不再放完成按钮
    private var editorCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                kindBadge
                Text(sourceLabel)
                    .font(AppTheme.sans(11))
                    .foregroundStyle(AppTheme.goldMuted)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text("\(editDraft.count)")
                    .font(AppTheme.sans(11).monospacedDigit())
                    .foregroundStyle(AppTheme.inkFaint)
            }

            ZStack(alignment: .bottom) {
                TextEditor(text: $editDraft)
                    .font(AppTheme.sans(16))
                    .lineSpacing(12)
                    .foregroundStyle(AppTheme.thoughtText)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 96, maxHeight: 180)
                    .focused(editingFocused)

                if showsEditorFade {
                    LinearGradient(
                        colors: [Color.white.opacity(0), Color.white],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 32)
                    .allowsHitTesting(false)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(AppTheme.gold, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.06), radius: 10, y: 3)
    }

    private var kindBadge: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(AppTheme.chipGrayFill)
                .frame(width: 22, height: 22)
            Image(systemName: "keyboard")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AppTheme.inkSecondary)
        }
    }

    private var sourceLabel: String {
        String(localized: "键盘输入 · \(DateFormatters.thoughtSource.string(from: thought.createdAt))")
    }

    /// 约超过 6 行可编高度时显示底部白渐变，暗示还能滚
    private var showsEditorFade: Bool {
        editDraft.count > 90 || editDraft.filter(\.isNewline).count >= 5
    }
}

// MARK: - Screenshot · 74% 宽 × 172pt 高 + 放大图标

struct ScreenshotPreview: View {
    let note: Note
    /// §5.3：固定 172pt（上限 200），不要按原图比例铺满
    private let maxCardHeight: CGFloat = 172

    var body: some View {
        // 先钉死高度，再 overlay GeometryReader，避免 GR 在 ScrollView 里向上侵占标题热区
        Color.clear
            .frame(height: maxCardHeight)
            .overlay {
                GeometryReader { geo in
                    let cardWidth = min(geo.size.width * 0.74, 270)
                    HStack {
                        Spacer(minLength: 0)
                        ZStack(alignment: .bottom) {
                            Group {
                                if let path = note.primaryImagePath, let image = ImageStore.load(relativePath: path) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    VStack(spacing: 0) {
                                        Text(placeholderCaption)
                                            .font(AppTheme.sans(8))
                                            .foregroundStyle(AppTheme.goldMuted)
                                            .tracking(1)
                                            .padding(.bottom, 8)
                                        Text(note.sourceText ?? "")
                                            .font(AppTheme.serif(11.5))
                                            .foregroundStyle(AppTheme.shotText)
                                            .lineSpacing(4)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .lineLimit(8)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 14)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                    .background(AppTheme.shotBackground)
                                }
                            }
                            .frame(width: cardWidth, height: maxCardHeight)
                            .clipped()

                            // 底边渐隐：暗示还有更多，点放大镜看全图
                            LinearGradient(
                                colors: [.clear, Color(hex: 0x1E1C16).opacity(0.35)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 48)
                            .allowsHitTesting(false)

                            HStack {
                                Spacer()
                                ZStack {
                                    Circle()
                                        .fill(Color(hex: 0x1E1C16).opacity(0.55))
                                        .frame(width: 26, height: 26)
                                    Image(systemName: "plus.magnifyingglass")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(AppTheme.cream)
                                }
                                .padding(8)
                            }
                        }
                        .frame(width: cardWidth, height: maxCardHeight)
                        .background(AppTheme.shotBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(AppTheme.ocrBorder, lineWidth: 0.5)
                        )
                        .shadow(color: Color(hex: 0x3C341C).opacity(0.08), radius: 5, y: 2)
                        Spacer(minLength: 0)
                    }
                }
            }
            .clipped()
    }

    private var placeholderCaption: String {
        let book = note.bookTitle ?? ""
        if book.isEmpty {
            return note.source.isEmpty
                ? String(localized: "截图")
                : L10n.displayTag(note.source)
        }
        return "\(L10n.displayTag(note.source)) · \(book)"
    }
}

#Preview {
    NavigationStack {
        NoteDetailView(note: Note(
            title: "把自己产品化",
            sourceText: "把自己产品化：找到独属于你的知识、热情和责任感的交集，然后放大它。",
            thoughts: [
                Thought(text: "产品化 = 代码 + 媒体")
            ],
            tags: ["《纳瓦尔宝典》"],
            source: "微信读书"
        ))
    }
    .modelContainer(for: [Note.self, Thought.self], inMemory: true)
}
