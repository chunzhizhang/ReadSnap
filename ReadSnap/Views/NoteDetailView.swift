//
//  NoteDetailView.swift
//  ReadSnap
//

import SwiftUI
import SwiftData
import ShiguangKit

struct NoteDetailView: View {
    @Bindable var note: Note
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var showThoughtSheet = false
    @State private var thoughtDraft = ""
    @State private var showShotFullscreen = false
    @State private var showShare = false
    @FocusState private var ocrFocused: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            AppTheme.detailBackground.ignoresSafeArea()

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
                    Text("我 的 想 法")
                        .font(AppTheme.sans(11))
                        .foregroundStyle(AppTheme.goldMuted)
                        .tracking(2)
                        .padding(.top, 18)
                        .padding(.bottom, 14)
                    thoughtsSection
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 130)
            }

            detailDock
                .padding(.bottom, 18)
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showThoughtSheet) {
            thoughtSheet
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(AppTheme.sheetBackground)
        }
        .fullScreenCover(isPresented: $showShotFullscreen) {
            ScreenshotFullscreenView(note: note) {
                showShotFullscreen = false
            }
        }
        .sheet(isPresented: $showShare) {
            ShareSheet(items: [NoteExporter.markdown(for: [note])])
                .presentationDetents([.medium, .large])
        }
        .preferredColorScheme(.light)
    }

    // MARK: - Top

    private var topBar: some View {
        HStack(alignment: .top) {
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

            Text(DateFormatters.noteCard.string(from: note.createdAt))
                .font(AppTheme.sans(11))
                .foregroundStyle(AppTheme.goldMuted)
                .multilineTextAlignment(.trailing)
                .padding(.top, 8)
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
                Text("OCR")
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

    @ViewBuilder
    private var thoughtsSection: some View {
        let items = note.sortedThoughts
        if items.isEmpty {
            Text("还没有想法，用底部麦克风说一句，或用键盘写一笔。")
                .font(AppTheme.sans(13))
                .foregroundStyle(AppTheme.goldMuted)
                .padding(.bottom, 8)
        } else {
            ForEach(items, id: \.id) { thought in
                ThoughtRow(thought: thought)
                    .padding(.bottom, 18)
            }
        }
    }

    // MARK: - Dock

    private var detailDock: some View {
        HStack(spacing: 14) {
            dockButton(systemName: "keyboard") {
                thoughtDraft = ""
                showThoughtSheet = true
            }

            Button {
                // M4 接入真实录音；M1 用模拟转写保证交互闭环
                appendMockVoiceThought()
            } label: {
                Image(systemName: "mic.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(AppTheme.goldInk)
                    .frame(width: 56, height: 56)
                    .background(AppTheme.cream)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)

            dockButton(systemName: "square.and.arrow.up") {
                showShare = true
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(AppTheme.dockBackground)
        .clipShape(Capsule())
    }

    private func dockButton(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(AppTheme.cream)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Thought sheet

    private var thoughtSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("记一条想法")
                .font(AppTheme.sans(15, weight: .medium))
                .foregroundStyle(AppTheme.ink)
                .padding(.bottom, 14)

            TextEditor(text: $thoughtDraft)
                .font(AppTheme.sans(15))
                .foregroundStyle(AppTheme.ink)
                .scrollContentBackground(.hidden)
                .frame(height: 110)
                .padding(10)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(AppTheme.buttonBorder, lineWidth: 0.5)
                )
                .overlay(alignment: .topLeading) {
                    if thoughtDraft.isEmpty {
                        Text("写下此刻的想法……")
                            .font(AppTheme.sans(15))
                            .foregroundStyle(AppTheme.inkFaint)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                    }
                }

            HStack(spacing: 12) {
                Button {
                    showThoughtSheet = false
                } label: {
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
                    saveThought()
                } label: {
                    Text("保存想法")
                        .font(AppTheme.sans(15))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(AppTheme.cream)
                        .background(AppTheme.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 14)
        }
        .padding(.horizontal, 22)
        .padding(.top, 22)
        .padding(.bottom, 40)
        .background(AppTheme.sheetBackground)
    }

    private func saveThought() {
        let v = thoughtDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return }
        let thought = Thought(text: v, isVoice: false)
        note.thoughts.append(thought)
        try? modelContext.save()
        showThoughtSheet = false
        thoughtDraft = ""
    }

    private func appendMockVoiceThought() {
        let thought = Thought(
            text: "这段话让我意识到，速记的关键不是记全，而是抓住当下那一瞬间的触动，之后再回来看就够了。",
            isVoice: true
        )
        note.thoughts.append(thought)
        try? modelContext.save()
    }
}

// MARK: - Thought row

private struct ThoughtRow: View {
    let thought: Thought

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
                Text(thought.text)
                    .font(AppTheme.sans(14))
                    .foregroundStyle(AppTheme.thoughtText)
                    .lineSpacing(14 * 0.8)
                    .fixedSize(horizontal: false, vertical: true)

                Text(sourceLabel)
                    .font(AppTheme.sans(10))
                    .foregroundStyle(AppTheme.goldMuted)
            }
        }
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
