//
//  ComposeSheet.swift
//  ReadSnap — §10 收集页：笔记｜拼长图两段切换
//

import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers
import ReadSnapKit
import ReadSnapShareSupport

struct ComposeSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(LicenseStore.self) private var license
    var onDismiss: () -> Void
    var onFreeLimitReached: (() -> Void)? = nil
    var onScreenRecPaywall: (() -> Void)? = nil
    var onStartStitch: ((StitchJob) -> Void)? = nil

    @State private var mode: Mode = .note
    @State private var text = ""
    @State private var tag = ""
    @State private var noteMedia: [ComposeMediaItem] = []
    @State private var stitchMedia: [ComposeMediaItem] = []
    @State private var isSaving = false
    @State private var toast: String?
    @State private var showCamera = false
    @State private var notePhotoItems: [PhotosPickerItem] = []
    @State private var stitchPhotoItems: [PhotosPickerItem] = []
    @State private var stitchVideoItems: [PhotosPickerItem] = []

    private enum Mode {
        case note
        case stitch
    }

    private var composeSplit: DerivedTitle.ComposeSplit {
        DerivedTitle.splitCompose(text)
    }

    private var canUseScreenRec: Bool {
        license.status == .trial || license.status == .premium
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            modeSegment
                .padding(.bottom, 14)

            if mode == .note {
                noteBody
            } else {
                stitchBody
            }

            primaryButton
                .padding(.top, 14)
        }
        .padding(.horizontal, 22)
        .padding(.top, 22)
        .padding(.bottom, 40)
        .background(AppTheme.sheetBackground)
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(AppTheme.sans(12))
                    .foregroundStyle(AppTheme.cream)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(AppTheme.ink.opacity(0.88))
                    .clipShape(Capsule())
                    .padding(.bottom, 12)
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(
                onImage: { image in
                    showCamera = false
                    appendNoteImage(image, label: String(localized: "compose.chip.photo"))
                },
                onCancel: { showCamera = false }
            )
            .ignoresSafeArea()
        }
        .onChange(of: notePhotoItems) { _, items in
            Task { await loadNotePhotos(items) }
        }
        .onChange(of: stitchPhotoItems) { _, items in
            Task { await loadStitchLibraryItems(items) }
        }
        .onChange(of: stitchVideoItems) { _, items in
            Task { await loadStitchVideos(items) }
        }
    }

    private var header: some View {
        HStack {
            Text("compose.title")
                .font(AppTheme.sans(12))
                .foregroundStyle(AppTheme.inkMuted)
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppTheme.inkMuted)
                    .frame(width: 28, height: 28)
                    .background(Color.white)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(AppTheme.buttonBorder, lineWidth: 0.5))
            }
            .buttonStyle(.plain)
        }
        .padding(.bottom, 12)
    }

    private var modeSegment: some View {
        HStack(spacing: 0) {
            segButton(.note, title: String(localized: "compose.mode.note"))
            segButton(.stitch, title: String(localized: "compose.mode.stitch"))
        }
        .padding(3)
        .background(Color(hex: 0xEEEBE3))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func segButton(_ m: Mode, title: String) -> some View {
        Button {
            mode = m
        } label: {
            Text(title)
                .font(AppTheme.sans(13, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .foregroundStyle(mode == m ? AppTheme.ink : AppTheme.inkMuted)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(mode == m ? Color.white : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Note

    private var noteBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $text)
                    .font(AppTheme.sans(15))
                    .foregroundStyle(AppTheme.ink)
                    .scrollContentBackground(.hidden)
                    .frame(height: 140)
                    .padding(10)

                if text.isEmpty {
                    Text("compose.placeholder")
                        .font(AppTheme.sans(14))
                        .foregroundStyle(Color(hex: 0x98937F))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 18)
                        .allowsHitTesting(false)
                }
            }
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(AppTheme.buttonBorder, lineWidth: 0.5)
            )

            Text(previewHint)
                .font(AppTheme.sans(11))
                .foregroundStyle(AppTheme.inkMuted)
                .padding(.top, 8)
                .frame(minHeight: 17)

            HStack(spacing: 10) {
                PhotosPicker(
                    selection: $notePhotoItems,
                    maxSelectionCount: 12,
                    matching: .images
                ) {
                    toolChip(icon: "photo.on.rectangle", title: String(localized: "compose.pickImages"))
                }

                Button {
                    guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                        flash(String(localized: "compose.noCamera"))
                        return
                    }
                    showCamera = true
                } label: {
                    toolChip(icon: "camera", title: String(localized: "compose.takePhoto"))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 12)

            mediaChips(noteMedia) { id in
                noteMedia.removeAll { $0.id == id }
            }

            TextField("compose.tagPlaceholder", text: $tag)
                .font(AppTheme.sans(13))
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(AppTheme.buttonBorder, lineWidth: 0.5)
                )
                .padding(.top, 12)
        }
    }

    // MARK: - Stitch

    private var stitchBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhotosPicker(
                selection: $stitchPhotoItems,
                maxSelectionCount: 30,
                matching: .any(of: [.images, .screenshots, .videos])
            ) {
                dashedEntry(
                    title: String(localized: "compose.stitch.pickTitle"),
                    subtitle: String(localized: "compose.stitch.pickSub")
                )
            }

            if stitchMedia.isEmpty {
                goldLiveCard
            }

            mediaChips(stitchMedia) { id in
                stitchMedia.removeAll { $0.id == id }
            }
        }
    }

    @ViewBuilder
    private var goldLiveCard: some View {
        let card = VStack(alignment: .leading, spacing: 6) {
            Text("compose.stitch.liveTitle")
                .font(AppTheme.sans(15, weight: .semibold))
                .foregroundStyle(AppTheme.premiumInk)
            Text("compose.stitch.liveSub")
                .font(AppTheme.sans(12))
                .foregroundStyle(AppTheme.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(AppTheme.premiumGoldFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(AppTheme.premiumGoldStroke, lineWidth: 1)
        )

        if canUseScreenRec {
            PhotosPicker(
                selection: $stitchVideoItems,
                maxSelectionCount: 3,
                matching: .videos
            ) {
                card
            }
        } else {
            Button {
                onDismiss()
                onScreenRecPaywall?()
            } label: {
                card
            }
            .buttonStyle(.plain)
        }
    }

    private func dashedEntry(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(AppTheme.sans(15, weight: .semibold))
                .foregroundStyle(AppTheme.ink)
            Text(subtitle)
                .font(AppTheme.sans(12))
                .foregroundStyle(AppTheme.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(style: StrokeStyle(lineWidth: 1.2, dash: [6, 4]))
                .foregroundStyle(Color(hex: 0xD9D4C6))
        )
    }

    private func toolChip(icon: String, title: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 13))
            Text(title)
                .font(AppTheme.sans(13))
        }
        .foregroundStyle(AppTheme.inkSecondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(AppTheme.buttonBorder, lineWidth: 0.5)
        )
    }

    private func mediaChips(_ items: [ComposeMediaItem], onRemove: @escaping (UUID) -> Void) -> some View {
        Group {
            if !items.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(items) { item in
                            HStack(spacing: 6) {
                                Text(item.isVideo ? "🎬" : "🖼")
                                Text(item.label)
                                    .font(AppTheme.sans(12))
                                    .foregroundStyle(AppTheme.ink)
                                Text(item.isVideo
                                     ? String(localized: "compose.chip.video")
                                     : String(localized: "compose.chip.shot"))
                                    .font(AppTheme.sans(10))
                                    .foregroundStyle(AppTheme.inkMuted)
                                Button {
                                    onRemove(item.id)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(AppTheme.inkMuted)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color.white)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(AppTheme.buttonBorder, lineWidth: 0.5))
                        }
                    }
                }
                .padding(.top, 10)
            }
        }
    }

    // MARK: - Primary

    private var primaryButton: some View {
        Button(action: primaryAction) {
            HStack {
                if isSaving { ProgressView().tint(AppTheme.cream) }
                Text(primaryTitle)
            }
            .font(AppTheme.sans(15))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(AppTheme.cream)
            .background(AppTheme.ink)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!canPrimary || isSaving)
        .opacity(canPrimary ? 1 : 0.45)
    }

    private var canPrimary: Bool {
        if mode == .note {
            let hasText = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return hasText || !noteMedia.isEmpty
        }
        let videos = stitchMedia.filter(\.isVideo).count
        let shots = stitchMedia.count - videos
        if videos > 0 { return true }
        return shots >= 2
    }

    private var primaryTitle: String {
        if mode == .note {
            if noteMedia.isEmpty { return String(localized: "compose.save") }
            return String(localized: "compose.saveOCR \(noteMedia.count)")
        }
        let videos = stitchMedia.filter(\.isVideo).count
        let shots = stitchMedia.count - videos
        if videos > 0 && shots > 0 { return String(localized: "compose.stitch.startMixed") }
        if videos > 0 { return String(localized: "compose.stitch.startVideo") }
        if shots <= 1 { return String(localized: "compose.stitch.needMore") }
        return String(localized: "compose.stitch.startShots \(shots)")
    }

    private var previewHint: String {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return String(localized: "compose.previewEmpty")
        }
        let split = composeSplit
        if let title = split.title, split.sourceText != nil {
            return String(localized: "compose.previewTitle \(title)")
        }
        if let title = split.title {
            return String(localized: "compose.previewTitleOnly \(title)")
        }
        return String(localized: "compose.previewBodyOnly")
    }

    private func primaryAction() {
        if mode == .note {
            Task { await saveNote() }
        } else {
            startStitch()
        }
    }

    private func saveNote() async {
        let split = DerivedTitle.splitCompose(text)
        let hasText = split.title != nil || split.sourceText != nil
        guard hasText || !noteMedia.isEmpty else { return }

        let countable = ShareInboxProcessor.countableNoteCount(in: modelContext)
        guard license.canCreateNote(currentCount: countable) else {
            onDismiss()
            onFreeLimitReached?()
            return
        }

        isSaving = true
        defer { isSaving = false }

        var label = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if label.isEmpty { label = noteMedia.isEmpty ? "手动创建" : "截图" }
        if label.hasPrefix("#") { label = String(label.dropFirst()) }

        var ocrChunks: [String] = []
        var paths: [String] = []
        for item in noteMedia {
            guard case .image(let image) = item.kind else { continue }
            if let path = try? ImageStore.save(image) {
                paths.append(path)
            }
            if let ocr = try? await OCRService.recognize(image: image),
               !ocr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ocrChunks.append(ocr)
            }
        }

        var bodyParts: [String] = []
        if let src = split.sourceText?.trimmingCharacters(in: .whitespacesAndNewlines), !src.isEmpty {
            bodyParts.append(src)
        }
        bodyParts.append(contentsOf: ocrChunks)
        let merged = bodyParts.joined(separator: "\n\n")

        let note: Note
        if noteMedia.isEmpty {
            note = Note(
                title: split.title,
                sourceText: split.sourceText,
                tags: [label],
                source: "手动创建"
            )
        } else {
            note = Note(
                title: split.title,
                sourceText: merged.isEmpty ? nil : merged,
                images: paths,
                tags: [label],
                source: "截图"
            )
        }

        modelContext.insert(note)
        try? modelContext.save()
        Note.dismissTutorials(in: modelContext)
        license.updateCachedNoteCount(
            ShareInboxProcessor.countableNoteCount(in: modelContext)
        )
        onDismiss()
    }

    private func startStitch() {
        let videos = stitchMedia.compactMap { item -> URL? in
            if case .video(let url) = item.kind { return url }
            return nil
        }
        let images = stitchMedia.compactMap { item -> UIImage? in
            if case .image(let img) = item.kind { return img }
            return nil
        }

        if !videos.isEmpty, !canUseScreenRec {
            onDismiss()
            onScreenRecPaywall?()
            return
        }
        if videos.isEmpty, images.count < 2 {
            flash(String(localized: "compose.stitch.needMoreToast"))
            return
        }

        let job = StitchJob(images: images, videoURLs: videos)
        onDismiss()
        onStartStitch?(job)
    }

    // MARK: - Pickers

    private func loadNotePhotos(_ items: [PhotosPickerItem]) async {
        defer { notePhotoItems = [] }
        for item in items {
            if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                await MainActor.run { flash(String(localized: "compose.noteNoVideo")) }
                continue
            }
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                await MainActor.run {
                    appendNoteImage(image, label: String(localized: "compose.chip.image"))
                }
            }
        }
    }

    private func loadStitchLibraryItems(_ items: [PhotosPickerItem]) async {
        defer { stitchPhotoItems = [] }
        var shotIndex = stitchMedia.filter { !$0.isVideo }.count
        for item in items {
            let isVideo = item.supportedContentTypes.contains(where: {
                $0.conforms(to: .movie) || $0.conforms(to: .mpeg4Movie) || $0.conforms(to: .quickTimeMovie)
            })
            if isVideo {
                if !canUseScreenRec {
                    await MainActor.run {
                        onDismiss()
                        onScreenRecPaywall?()
                    }
                    return
                }
                if let movie = try? await item.loadTransferable(type: MovieFile.self) {
                    await MainActor.run {
                        stitchMedia.append(
                            ComposeMediaItem(
                                kind: .video(movie.url),
                                label: String(localized: "compose.chip.recording")
                            )
                        )
                    }
                }
                continue
            }
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                shotIndex += 1
                let n = shotIndex
                await MainActor.run {
                    stitchMedia.append(
                        ComposeMediaItem(
                            kind: .image(image),
                            label: String(localized: "compose.chip.shotN \(n)")
                        )
                    )
                }
            }
        }
    }

    private func loadStitchVideos(_ items: [PhotosPickerItem]) async {
        defer { stitchVideoItems = [] }
        guard canUseScreenRec else {
            await MainActor.run {
                onDismiss()
                onScreenRecPaywall?()
            }
            return
        }
        for item in items {
            if let movie = try? await item.loadTransferable(type: MovieFile.self) {
                await MainActor.run {
                    stitchMedia.append(
                        ComposeMediaItem(
                            kind: .video(movie.url),
                            label: String(localized: "compose.chip.recording")
                        )
                    )
                }
            }
        }
    }

    private func appendNoteImage(_ image: UIImage, label: String) {
        noteMedia.append(ComposeMediaItem(kind: .image(image), label: label))
    }

    private func flash(_ message: String) {
        withAnimation { toast = message }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            await MainActor.run { withAnimation { toast = nil } }
        }
    }
}

private struct MovieFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let temp = FileManager.default.temporaryDirectory
                .appendingPathComponent("ReadSnap-Video-\(UUID().uuidString).\(ext)")
            try? FileManager.default.removeItem(at: temp)
            try FileManager.default.copyItem(at: received.file, to: temp)
            return MovieFile(url: temp)
        }
    }
}
