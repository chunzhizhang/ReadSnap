//
//  NoteDetailView.swift
//  ReadSnap — 对齐 DEV-SPEC §5.3 / 原型详情页
//

import SwiftUI
import SwiftData
import ReadSnapKit

struct NoteDetailView: View {
    @Bindable var note: Note
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var showShotFullscreen = false
    @State private var showShare = false
    @State private var showMoreMenu = false
    @State private var isComposing = false
    @State private var composerDraft = ""
    @State private var composerIsVoice = false
    @State private var editingThoughtID: UUID?
    @State private var editDraft = ""
    @State private var isEditingTitle = false
    @State private var titleDraft = ""
    @State private var ocrExpanded = false
    @FocusState private var ocrFocused: Bool
    @FocusState private var composerFocused: Bool
    @FocusState private var editingFocused: Bool
    @FocusState private var titleFocused: Bool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    topBar
                    tagsRow
                        .padding(.top, 14)

                    titleBlock
                        .padding(.top, 16)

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
            .background(AppTheme.detailBackground.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomBar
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
            .onAppear { scrubExistingOCRIfNeeded() }
            .onChange(of: ocrFocused) { _, focused in
                if focused { ocrExpanded = true }
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $showShotFullscreen) {
            ScreenshotFullscreenView(note: note) {
                showShotFullscreen = false
            }
        }
        .sheet(isPresented: $showShare) {
            ShareSheet(items: [NoteExporter.markdown(for: [note])])
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog("更多", isPresented: $showMoreMenu, titleVisibility: .hidden) {
            Button("编辑标题") {
                titleDraft = note.title ?? note.displayTitle
                isEditingTitle = true
                titleFocused = true
            }
            Button("分享卡片") { showShare = true }
            Button("导出本条") { showShare = true }
            Button("删除", role: .destructive) {
                modelContext.delete(note)
                try? modelContext.save()
                dismiss()
            }
            Button("取消", role: .cancel) {}
        }
        .preferredColorScheme(.light)
    }

    // MARK: - Top

    private var topBar: some View {
        HStack(alignment: .center) {
            Button { dismiss() } label: {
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

                Button { showMoreMenu = true } label: {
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

    private var tagsRow: some View {
        HStack(spacing: 8) {
            ForEach(Array(note.displayTags.enumerated()), id: \.offset) { _, tag in
                let label = tag == "截图" ? "#截图" : (tag.hasPrefix("《") ? "#\(tag)" : "#\(tag)")
                ChipView(text: label, style: .detail)
            }
            Spacer(minLength: 0)
        }
    }

    private var titleBlock: some View {
        Group {
            if isEditingTitle {
                TextField("标题", text: $titleDraft)
                    .font(AppTheme.sans(20, weight: .medium))
                    .foregroundStyle(AppTheme.ink)
                    .focused($titleFocused)
                    .onSubmit {
                        note.title = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                        try? modelContext.save()
                        isEditingTitle = false
                    }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    if note.titleIsFromVoice {
                        Image(systemName: "mic")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(AppTheme.voiceIconInk)
                            .padding(.top, 6)
                    }
                    Text(note.displayTitle.isEmpty ? "纯图片" : note.displayTitle)
                        .font(AppTheme.sans(20, weight: .medium))
                        .foregroundStyle(note.displayTitle.isEmpty ? AppTheme.inkFaint : AppTheme.ink)
                        .lineSpacing(6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onTapGesture {
                            titleDraft = note.title ?? note.displayTitle
                            isEditingTitle = true
                            titleFocused = true
                        }
                }
            }
        }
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
                    .onTapGesture { showShotFullscreen = true }

                if let text = note.sourceText, !text.isEmpty {
                    Text("OCR · 识别文字，点击可编辑")
                        .font(AppTheme.sans(10))
                        .foregroundStyle(AppTheme.goldMuted)
                        .padding(.top, 16)

                    ocrBody(text: text)
                        .padding(.top, 8)
                } else {
                    Text("未识别到可用文字 · 可点截图查看原图")
                        .font(AppTheme.sans(12))
                        .foregroundStyle(AppTheme.inkFaint)
                        .padding(.top, 14)
                }
            } else {
                TextField("", text: Binding(
                    get: { note.sourceText ?? "" },
                    set: { note.sourceText = $0 }
                ), axis: .vertical)
                .font(AppTheme.serif(17))
                .foregroundStyle(AppTheme.sourceText)
                .lineSpacing(6)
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
                TextField("", text: Binding(
                    get: { note.sourceText ?? "" },
                    set: { note.sourceText = $0 }
                ), axis: .vertical)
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

    private func scrubExistingOCRIfNeeded() {
        guard let raw = note.sourceText, raw.looksLikeDirtyOCR else { return }
        let cleaned = raw.cleanOCRText()
        guard cleaned != raw else { return }
        note.sourceText = cleaned.isEmpty ? nil : cleaned
        note.tags.removeAll { ["未命名", "未命名截图", "未命名摘录"].contains($0) }
        try? modelContext.save()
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
        let title = count > 0 ? "我 的 想 法 · \(count)" : "我 的 想 法"
        return Text(title)
            .font(AppTheme.sans(11))
            .foregroundStyle(AppTheme.goldMuted)
            .tracking(2)
    }

    @ViewBuilder
    private var thoughtsSection: some View {
        let items = note.sortedThoughts
        if items.isEmpty && !isComposing {
            Text("还没有想法。点下方「新增想法」，写一句或说一句。")
                .font(AppTheme.sans(13))
                .foregroundStyle(AppTheme.goldMuted)
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
        } else {
            ForEach(items, id: \.id) { thought in
                ThoughtRow(
                    thought: thought,
                    isEditing: editingThoughtID == thought.id,
                    editDraft: $editDraft,
                    editingFocused: $editingFocused,
                    onBeginEdit: {
                        commitCurrentEditIfNeeded()
                        closeComposer()
                        editingThoughtID = thought.id
                        editDraft = thought.text
                    },
                    onCommit: { commitEdit(of: thought) }
                )
                .id(thought.id)
            }
        }
    }

    private var composerBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $composerDraft)
                    .font(AppTheme.sans(14))
                    .foregroundStyle(AppTheme.sourceText)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 52, maxHeight: 140)
                    .focused($composerFocused)

                if composerDraft.isEmpty {
                    Text("写下此刻的想法…")
                        .font(AppTheme.sans(14))
                        .foregroundStyle(AppTheme.inkFaint)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
            }

            HStack {
                Text(composerIsVoice ? "语音转写可继续编辑" : "可打字，也可点麦克风说")
                    .font(AppTheme.sans(11))
                    .foregroundStyle(AppTheme.inkFaint)
                Spacer()
                Button("取消") { closeComposer() }
                    .font(AppTheme.sans(12))
                    .foregroundStyle(AppTheme.inkMuted)
                Button {
                    submitComposer()
                } label: {
                    Text("保存")
                        .font(AppTheme.sans(13))
                        .foregroundStyle(AppTheme.cream)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(AppTheme.ink)
                        .clipShape(Capsule())
                        .opacity(composerDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.35 : 1)
                }
                .buttonStyle(.plain)
                .disabled(composerDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(AppTheme.gold, lineWidth: 1)
        )
        .shadow(color: AppTheme.chipInk.opacity(0.08), radius: 5, y: 2)
    }

    /// §5.3：safeAreaInset 吸底，禁止 ZStack overlay
    private var bottomBar: some View {
        HStack(spacing: 10) {
            Button {
                commitCurrentEditIfNeeded()
                composerDraft = ""
                composerIsVoice = false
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

            Button {
                // M4：沉浸式录音；现用就地模拟保证交互
                commitCurrentEditIfNeeded()
                composerIsVoice = true
                composerDraft = "这段话说的其实就是：不必记全，留住此刻的触动就够了。"
                withAnimation { isComposing = true }
            } label: {
                Image(systemName: "mic")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(AppTheme.cream)
                    .frame(width: 46, height: 46)
                    .background(AppTheme.ink)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .background(
            AppTheme.detailBackground
                .shadow(color: Color.black.opacity(0.04), radius: 8, y: -2)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    // MARK: - Actions

    private func submitComposer() {
        let v = composerDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        note.thoughts.append(Thought(text: v, isVoice: composerIsVoice))
        try? modelContext.save()
        closeComposer()
    }

    private func closeComposer() {
        isComposing = false
        composerDraft = ""
        composerIsVoice = false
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
    @Binding var editDraft: String
    var editingFocused: FocusState<Bool>.Binding
    var onBeginEdit: () -> Void
    var onCommit: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(thought.isVoice ? AppTheme.voiceIconFill : AppTheme.chipGrayFill)
                    .frame(width: 26, height: 26)
                Image(systemName: thought.isVoice ? "mic" : "keyboard")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(thought.isVoice ? AppTheme.voiceIconInk : AppTheme.inkSecondary)
            }
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 6) {
                if isEditing {
                    TextEditor(text: $editDraft)
                        .font(AppTheme.sans(14))
                        .foregroundStyle(AppTheme.thoughtText)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 26)
                        .focused(editingFocused)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(thought.text)
                        .font(AppTheme.sans(14))
                        .foregroundStyle(AppTheme.thoughtText)
                        .lineSpacing(14 * 0.8)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onBeginEdit)
                }

                HStack {
                    Text(sourceLabel)
                        .font(AppTheme.sans(10))
                        .foregroundStyle(AppTheme.goldMuted)
                    Spacer()
                    if isEditing {
                        Button("完成", action: onCommit)
                            .font(AppTheme.sans(10))
                            .foregroundStyle(AppTheme.dividerGold)
                    } else {
                        Text("点击编辑")
                            .font(AppTheme.sans(10))
                            .foregroundStyle(AppTheme.dividerGold)
                            .opacity(0.7)
                            .onTapGesture(perform: onBeginEdit)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isEditing ? Color.white.opacity(0.85) : Color.clear)
        )
        .padding(.bottom, 2)
    }

    private var sourceLabel: String {
        let kind = thought.isVoice ? "语音转写" : "键盘输入"
        return "\(kind) · \(DateFormatters.thoughtSource.string(from: thought.createdAt))"
    }
}

// MARK: - Screenshot · 74% 宽 × 172pt 高 + 放大图标

struct ScreenshotPreview: View {
    let note: Note
    /// 长截图限高，保证首屏能看到 OCR
    private let maxCardHeight: CGFloat = 260

    var body: some View {
        GeometryReader { geo in
            let cardWidth = min(geo.size.width * 0.74, 270)
            HStack {
                Spacer(minLength: 0)
                ZStack(alignment: .bottom) {
                    Group {
                        if let path = note.imagePath, let image = ImageStore.load(relativePath: path) {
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
        .frame(height: maxCardHeight)
    }

    private var placeholderCaption: String {
        let book = note.bookTitle ?? ""
        if book.isEmpty { return note.source.isEmpty ? "截图" : note.source }
        return "\(note.source) · \(book)"
    }
}

private struct ScreenshotFullscreenView: View {
    let note: Note
    var onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.94).ignoresSafeArea()
            if let path = note.imagePath, let image = ImageStore.load(relativePath: path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(20)
            } else {
                Text(note.sourceText ?? "")
                    .font(AppTheme.serif(16))
                    .foregroundStyle(AppTheme.cream)
                    .padding(30)
            }
        }
        .onTapGesture(perform: onClose)
        .preferredColorScheme(.dark)
    }
}

#Preview {
    NavigationStack {
        NoteDetailView(note: Note(
            title: "把自己产品化",
            sourceText: "把自己产品化：找到独属于你的知识、热情和责任感的交集，然后放大它。",
            thoughts: [
                Thought(text: "产品化 = 代码 + 媒体", isVoice: false)
            ],
            tags: ["《纳瓦尔宝典》"],
            source: "微信读书"
        ))
    }
    .modelContainer(for: [Note.self, Thought.self], inMemory: true)
}
