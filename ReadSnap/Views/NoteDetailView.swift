//
//  NoteDetailView.swift
//  ReadSnap
//
//  v3：取消悬浮操作坞；想法就地编辑；「＋ 新增想法」内联入口。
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
    @FocusState private var ocrFocused: Bool
    @FocusState private var composerFocused: Bool
    @FocusState private var editingFocused: Bool

    var body: some View {
        ZStack {
            AppTheme.detailBackground.ignoresSafeArea()

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        topBar
                        tagsRow
                            .padding(.top, 14)
                        sourceBlock
                            .padding(.top, 20)
                        thoughtsDivider
                            .padding(.top, 26)
                            .padding(.horizontal, 4)

                        thoughtsHeader
                            .padding(.top, 18)
                            .padding(.bottom, 8)

                        thoughtsSection

                        if isComposing {
                            composerBox
                                .id("composer")
                                .padding(.top, 6)
                        } else {
                            addThoughtButton
                                .padding(.top, 6)
                        }

                        Color.clear.frame(height: 20)
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 130)
                }
                .scrollDismissesKeyboard(.interactively)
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
            Button("导出分享") { showShare = true }
            Button("复制原文") {
                UIPasteboard.general.string = note.sourceText ?? ""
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
                    .multilineTextAlignment(.trailing)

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
            ChipView(text: "#\(note.bookTitle)", style: .detail)
            ChipView(text: "# 来自\(note.source)", style: .detail)
            Spacer(minLength: 0)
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

                ocrEditableBlock
                    .padding(.top, 12)
            } else {
                Text(note.sourceText ?? "")
                    .font(AppTheme.serif(17))
                    .foregroundStyle(AppTheme.sourceText)
                    .lineSpacing(17)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.sourceBlockBackground)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 12, topTrailingRadius: 12, style: .continuous))
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(AppTheme.gold)
                .frame(width: 2.5)
        }
    }

    private var ocrEditableBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
                Text("OCR · 可编辑")
                    .font(AppTheme.sans(10))
                    .foregroundStyle(AppTheme.goldMuted)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(AppTheme.ocrBorder, lineWidth: 0.5)
                    )

                TextField("", text: Binding(
                    get: { note.sourceText ?? "" },
                    set: { note.sourceText = $0 }
                ), axis: .vertical)
                .font(AppTheme.sans(12))
                .foregroundStyle(Color(hex: 0x8A8378))
                .lineLimit(1...8)
                .focused($ocrFocused)
            }

            Text("点击截图可全屏查看 · OCR 文本可编辑")
                .font(AppTheme.sans(10))
                .foregroundStyle(AppTheme.ocrHint)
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
            Text("还没有想法。点下面的「新增想法」，写一句或说一句。")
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
                    onCommit: {
                        commitEdit(of: thought)
                    }
                )
                .id(thought.id)
            }
        }
    }

    private var addThoughtButton: some View {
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
            .padding(.vertical, 15)
            .background(Color.white.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(AppTheme.goldSoft, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            )
        }
        .buttonStyle(.plain)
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
                    .onChange(of: composerDraft) { _, _ in
                        // 手动改字则视为键盘输入
                        if composerIsVoice, !composerDraft.isEmpty {
                            // 保留 voice 标记直到保存；用户继续编辑仍可 isVoice
                        }
                    }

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

                HStack(spacing: 8) {
                    Button {
                        // M4 接真实录音；此处模拟就地转写，保证交互闭环
                        insertMockVoiceTranscription()
                    } label: {
                        Image(systemName: "mic")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(AppTheme.inkSecondary)
                            .frame(width: 34, height: 34)
                            .background(AppTheme.chipGrayFill)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)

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

    // MARK: - Actions

    private func submitComposer() {
        let v = composerDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        let thought = Thought(text: v, isVoice: composerIsVoice)
        note.thoughts.append(thought)
        try? modelContext.save()
        closeComposer()
    }

    private func closeComposer() {
        isComposing = false
        composerDraft = ""
        composerIsVoice = false
        composerFocused = false
    }

    private func insertMockVoiceTranscription() {
        composerIsVoice = true
        composerDraft = "这段话说的其实就是：不必记全，留住此刻的触动就够了。"
        composerFocused = true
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

// MARK: - Thought row（可就地编辑）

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

// MARK: - Screenshot preview / fullscreen

struct ScreenshotPreview: View {
    let note: Note
    var fillsWidth = true

    var body: some View {
        Group {
            if let path = note.imagePath, let image = ImageStore.load(relativePath: path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 0) {
                    Text(shotTitle)
                        .font(AppTheme.sans(10))
                        .foregroundStyle(AppTheme.goldMuted)
                        .tracking(1)
                        .padding(.bottom, 14)

                    Text(note.sourceText ?? "")
                        .font(AppTheme.serif(14.5))
                        .foregroundStyle(AppTheme.shotText)
                        .lineSpacing(14.5 * 0.9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 26)
                .frame(maxWidth: .infinity)
                .background(AppTheme.shotBackground)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(AppTheme.ocrBorder, lineWidth: 0.5)
        )
    }

    private var shotTitle: String {
        "\(note.source) · \(note.bookTitle)"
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
                ScreenshotPreview(note: note)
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
