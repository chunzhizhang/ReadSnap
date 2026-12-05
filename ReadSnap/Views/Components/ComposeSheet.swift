//
//  ComposeSheet.swift
//  ReadSnap — §10.1 v7.8/v7.9：备忘录式全屏编辑 + 底部浮动工具条；拼长图以附件回页
//

import SwiftUI
import SwiftData
import Photos
import PhotosUI
import UniformTypeIdentifiers
import ReadSnapKit
import ReadSnapShareSupport
import ReadSnapStitch

struct ComposeSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(LicenseStore.self) private var license
    var onDismiss: () -> Void
    var onFreeLimitReached: (() -> Void)? = nil
    var onScreenRecPaywall: (() -> Void)? = nil
    /// 主 App 收到 Broadcast 产物时写入，本页消费为长图附件
    @Binding var incomingBroadcastURL: URL?

    @State private var text = ""
    @State private var tag = ""
    @State private var showTagRow = false
    @State private var media: [ComposeMediaItem] = []
    @State private var isSaving = false
    @State private var toast: String?
    @State private var showCamera = false
    @State private var showStitchMenu = false
    @State private var showNotePicker = false
    @State private var showStitchPicker = false
    @State private var notePhotoItems: [PhotosPickerItem] = []
    @State private var stitchPhotoItems: [PhotosPickerItem] = []
    @State private var stitchJob: StitchJob?
    @State private var previewItem: ComposeMediaItem?
    /// Broadcast 已拼好 PNG：导入附件时的遮罩态
    @State private var isImportingBroadcast = false
    /// 首次实时录屏三步引导（只出现一次）
    @State private var showLiveGuide = false
    @AppStorage(LiveBroadcastGuideSheet.seenKey) private var liveGuideSeen = false
    @FocusState private var editorFocused: Bool
    @Environment(\.openURL) private var openURL

    private var composeSplit: DerivedTitle.ComposeSplit {
        DerivedTitle.splitCompose(text)
    }

    private var canUseScreenRec: Bool { license.canUseScreenRec }

    private var hasLongImage: Bool { media.contains(where: \.isLongImage) }

    private var canSave: Bool {
        let hasText = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasText || !media.isEmpty
    }

    private var saveTitle: String {
        let shots = media.filter { !$0.isLongImage }.count
        let longs = media.filter(\.isLongImage).count
        if shots > 0, longs > 0 {
            return String(localized: "compose.savePhotosWithLong \(shots)")
        }
        if longs > 0 {
            return String(localized: "compose.saveWithLong")
        }
        if shots > 0 {
            return String(localized: "compose.savePhotos \(shots)")
        }
        return String(localized: "compose.save")
    }

    var body: some View {
        ZStack {
            AppTheme.listBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                navBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        editorBlock
                        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            previewHint
                                .padding(.horizontal, 24)
                                .padding(.top, 4)
                        }
                        mediaList
                            .padding(.horizontal, 24)
                            .padding(.top, media.isEmpty ? 0 : 10)
                    }
                    .padding(.bottom, 120)
                }
                .scrollDismissesKeyboard(.interactively)
            }

            if showStitchMenu {
                stitchActionOverlay
            }

            if showLiveGuide {
                LiveBroadcastGuideSheet(
                    onDismissMask: { showLiveGuide = false },
                    onStartRecording: {
                        // 只开录，不永久关闭引导
                        showLiveGuide = false
                    },
                    onDontShowAgain: {
                        liveGuideSeen = true
                        showLiveGuide = false
                    },
                    onOpenTutorial: {
                        openURL(LiveBroadcastGuideSheet.tutorialURL)
                    }
                )
            }

            if isImportingBroadcast {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(AppTheme.premiumGold)
                    Text("compose.broadcast.importing")
                        .font(AppTheme.sans(14, weight: .medium))
                        .foregroundStyle(AppTheme.ink)
                }
                .padding(22)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !showStitchMenu, !showLiveGuide {
                bottomChrome
            }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(AppTheme.sans(12))
                    .foregroundStyle(AppTheme.cream)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(AppTheme.ink.opacity(0.88))
                    .clipShape(Capsule())
                    .padding(.bottom, 100)
            }
        }
        .photosPicker(
            isPresented: $showNotePicker,
            selection: $notePhotoItems,
            maxSelectionCount: 12,
            matching: .images
        )
        .photosPicker(
            isPresented: $showStitchPicker,
            selection: $stitchPhotoItems,
            maxSelectionCount: 30,
            // v7.11：截图拼接熔断，拼长图入口只选录屏视频（§10.1 / §10.3）
            matching: StitchFeatureFlags.screenshotStitchEnabled
                ? .any(of: [.images, .screenshots, .videos])
                : .videos
        )
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(
                onImage: { image in
                    showCamera = false
                    appendShot(image, label: String(localized: "compose.chip.photo"))
                },
                onCancel: { showCamera = false }
            )
            .ignoresSafeArea()
        }
        .fullScreenCover(item: $stitchJob) { job in
            StitchFlowView(
                job: job,
                onFinished: { attachment in
                    let added = appendLong(attachment)
                    if added {
                        flash(String(localized: "stitch.toast.attached"))
                    }
                    cleanupBroadcastArtifacts(job)
                },
                onClose: {
                    cleanupBroadcastArtifacts(job)
                    stitchJob = nil
                }
            )
        }
        .fullScreenCover(item: $previewItem) { item in
            if let img = item.uiImage {
                ComposeImagePreview(
                    image: img,
                    onClose: { previewItem = nil },
                    onToast: { flash($0) }
                )
            }
        }
        .onChange(of: notePhotoItems) { _, items in
            Task { await loadNotePhotos(items) }
        }
        .onChange(of: stitchPhotoItems) { _, items in
            Task { await loadStitchLibraryItems(items) }
        }
        .onChange(of: incomingBroadcastURL) { _, url in
            guard let url else { return }
            consumeBroadcast(url)
        }
        .onAppear {
            if let url = incomingBroadcastURL {
                consumeBroadcast(url)
            }
        }
    }

    // MARK: - Nav

    private var navBar: some View {
        HStack {
            Button(action: onDismiss) {
                Text("compose.cancel")
                    .font(AppTheme.sans(15))
                    .foregroundStyle(AppTheme.inkMuted)
            }
            .buttonStyle(.plain)
            .frame(minWidth: 52, alignment: .leading)

            Spacer()

            Text("compose.title")
                .font(AppTheme.sans(15, weight: .semibold))
                .foregroundStyle(AppTheme.ink)

            Spacer()

            Button {
                Task { await saveNote() }
            } label: {
                if isSaving {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text(saveTitle)
                        .font(AppTheme.sans(15, weight: .medium))
                        .foregroundStyle(canSave ? AppTheme.chipInk : Color(hex: 0xC9BFA6))
                }
            }
            .buttonStyle(.plain)
            .disabled(!canSave || isSaving)
            .frame(minWidth: 52, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    // MARK: - Editor

    private var editorBlock: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .font(AppTheme.sans(17))
                .foregroundStyle(AppTheme.ink)
                .lineSpacing(6)
                .scrollContentBackground(.hidden)
                .focused($editorFocused)
                .frame(minHeight: 280)
                .padding(.horizontal, 20)
                .padding(.top, 8)

            if text.isEmpty {
                Text("compose.placeholder")
                    .font(AppTheme.sans(17))
                    .foregroundStyle(Color(hex: 0xBDB9AC))
                    .padding(.horizontal, 26)
                    .padding(.top, 16)
                    .allowsHitTesting(false)
            }
        }
    }

    private var previewHint: some View {
        Text(previewLine)
            .font(AppTheme.sans(11))
            .foregroundStyle(AppTheme.inkMuted)
            .frame(minHeight: 16)
    }

    private var previewLine: String {
        let split = composeSplit
        if let title = split.title, split.sourceText != nil {
            return String(localized: "compose.previewTitle \(title)")
        }
        if let title = split.title {
            return String(localized: "compose.previewTitleOnly \(title)")
        }
        return String(localized: "compose.previewBodyOnly")
    }

    // MARK: - Media list（§10.1：内联缩略卡，与详情页同规格）

    private var mediaList: some View {
        Group {
            if !media.isEmpty {
                VStack(spacing: 12) {
                    ForEach(media) { item in
                        AttachmentCard(
                            image: item.uiImage,
                            caption: item.isLongImage
                                ? String(localized: "compose.att.captionLong")
                                : item.label,
                            onTap: { previewItem = item },
                            onRemove: { media.removeAll { $0.id == item.id } }
                        )
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    // MARK: - Bottom chrome

    private var bottomChrome: some View {
        VStack(spacing: 8) {
            if showTagRow {
                TextField("compose.tagPlaceholder", text: $tag)
                    .font(AppTheme.sans(13.5))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(AppTheme.buttonBorder, lineWidth: 0.5)
                    )
                    .padding(.horizontal, 24)
            }

            floatingToolbar
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
        }
        .padding(.top, 6)
        .background(Color.clear)
    }

    private var floatingToolbar: some View {
        HStack(spacing: 0) {
            toolbarButton(system: "photo.on.rectangle") {
                editorFocused = false
                showNotePicker = true
            }
            toolbarButton(system: "camera") {
                editorFocused = false
                guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                    flash(String(localized: "compose.noCamera"))
                    return
                }
                showCamera = true
            }
            toolbarButton(system: "puzzlepiece.extension.fill", gold: true) {
                editorFocused = false
                showStitchMenu = true
            }
            toolbarButton(system: "number", selected: showTagRow) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showTagRow.toggle()
                }
            }
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 6)
        .background(.ultraThinMaterial)
        .background(Color.white.opacity(0.94))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color(hex: 0xDDD9CC), lineWidth: 0.5)
        )
        .shadow(color: Color(hex: 0x463714).opacity(0.13), radius: 14, y: 8)
    }

    private func toolbarButton(
        system: String,
        gold: Bool = false,
        selected: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(gold ? AppTheme.premiumGold : AppTheme.inkSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(selected ? Color(hex: 0xF7F1DF) : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Stitch action sheet（对齐原型 .act-sheet / .act-item）

    private var stitchActionOverlay: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.38)
                .ignoresSafeArea()
                .onTapGesture { showStitchMenu = false }

            VStack(spacing: 6) {
                Text("compose.stitch.menuTitle")
                    .font(AppTheme.sans(12))
                    .foregroundStyle(Color(hex: 0x9C9585))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, 4)

                Button {
                    showStitchMenu = false
                    showStitchPicker = true
                } label: {
                    actItemLabel(
                        title: String(localized: "compose.stitch.pickTitle"),
                        titleColor: AppTheme.ink,
                        subtitle: pickSubtitle
                    )
                }
                .buttonStyle(.plain)

                liveStitchRow

                Button {
                    showStitchMenu = false
                } label: {
                    Text("compose.stitch.cancel")
                        .font(AppTheme.sans(15, weight: .semibold))
                        .foregroundStyle(AppTheme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(Color(hex: 0xF6F4EE))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(10)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 原型：选择**已录制的屏幕视频**，自动转长图 · …
    private var pickSubtitle: Text {
        Text("compose.stitch.pickSubPrefix")
            + Text("compose.stitch.pickSubEmphasis").fontWeight(.semibold)
            + Text("compose.stitch.pickSubSuffix")
    }

    private func actItemLabel(title: String, titleColor: Color, subtitle: Text) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(AppTheme.sans(15, weight: .semibold))
                .foregroundStyle(titleColor)
            subtitle
                .font(AppTheme.sans(11.5))
                .foregroundStyle(Color(hex: 0x9C9585))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var liveStitchRow: some View {
        ZStack {
            actItemLabel(
                title: String(localized: "compose.stitch.liveTitle"),
                titleColor: AppTheme.chipInk, // 原型 .act-item.gold → #854F0B
                subtitle: Text(liveSubtitle)
            )

            if canUseScreenRec {
                if liveGuideSeen {
                    BroadcastPickerView(onActivate: { showStitchMenu = false })
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            showStitchMenu = false
                            showLiveGuide = true
                        }
                }
            } else {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        showStitchMenu = false
                        onScreenRecPaywall?()
                    }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .fixedSize(horizontal: false, vertical: true)
    }

    /// 试用 / 高级版不限；免费版显示剩余每日额度
    private var liveSubtitle: String {
        switch license.status {
        case .premium:
            return String(localized: "compose.stitch.liveSubPremium")
        case .trial:
            return String(localized: "compose.stitch.liveSubUnlimited")
        case .free:
            let left = license.remainingScreenRecQuota
            if left > 0 {
                return String(localized: "compose.stitch.liveSubQuota \(left)")
            }
            return String(localized: "compose.stitch.quotaExhaustedToast")
        }
    }

    // MARK: - Save

    private func saveNote() async {
        let split = DerivedTitle.splitCompose(text)
        let hasText = split.title != nil || split.sourceText != nil
        guard hasText || !media.isEmpty else { return }

        let countable = ShareInboxProcessor.countableNoteCount(in: modelContext)
        guard license.canCreateNote(currentCount: countable) else {
            onDismiss()
            onFreeLimitReached?()
            return
        }

        isSaving = true
        defer { isSaving = false }

        var label = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if label.isEmpty {
            if hasLongImage && media.allSatisfy(\.isLongImage) {
                label = String(localized: "compose.defaultTag.long")
            } else if media.contains(where: { !$0.isLongImage }) {
                label = String(localized: "compose.defaultTag.shot")
            } else {
                label = String(localized: "compose.defaultTag.manual")
            }
        }
        if label.hasPrefix("#") { label = String(label.dropFirst()) }

        // v7.15：保存不跑 OCR——图片即存即见；需要文字在详情页 / 查看器按需提取
        var paths: [String] = []
        let shots = media.filter { !$0.isLongImage }
        let longs = media.filter(\.isLongImage)

        for item in shots {
            guard case .image(let image) = item.kind else { continue }
            if let path = try? ImageStore.save(image) {
                paths.append(path)
            }
        }
        for item in longs {
            if let path = item.storedPath {
                paths.append(path)
            } else if case .longImage(let image, _, _) = item.kind,
                      let path = try? ImageStore.savePNG(image) {
                paths.append(path)
            }
        }

        let typedBody = split.sourceText?.trimmingCharacters(in: .whitespacesAndNewlines)
        let body: String? = {
            guard let typedBody, !typedBody.isEmpty else { return nil }
            return typedBody
        }()

        let source: String
        if !longs.isEmpty && shots.isEmpty {
            source = String(localized: "compose.source.stitch")
        } else if !shots.isEmpty {
            source = String(localized: "compose.source.shot")
        } else {
            source = String(localized: "compose.source.manual")
        }

        let title: String? = {
            if let t = split.title { return t }
            if !longs.isEmpty && shots.isEmpty && !hasText {
                return String(localized: "compose.defaultTitle.long")
            }
            return nil
        }()

        let note = Note(
            title: title,
            sourceText: body,
            images: paths,
            tags: [label],
            source: source
        )

        modelContext.insert(note)
        try? modelContext.save()
        license.updateCachedNoteCount(
            ShareInboxProcessor.countableNoteCount(in: modelContext)
        )
        onDismiss()
        DispatchQueue.main.async {
            Note.dismissTutorials(in: modelContext)
        }
    }

    // MARK: - Pickers / stitch

    private func loadNotePhotos(_ items: [PhotosPickerItem]) async {
        defer { notePhotoItems = [] }
        for item in items {
            if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                await MainActor.run {
                    flash(String(localized: "compose.noteNoVideo"))
                }
                continue
            }
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                await MainActor.run {
                    appendShot(image, label: String(localized: "compose.chip.image"))
                }
            }
        }
    }

    private func loadStitchLibraryItems(_ items: [PhotosPickerItem]) async {
        defer { stitchPhotoItems = [] }
        var images: [UIImage] = []
        var videos: [URL] = []

        for item in items {
            let isVideo = item.supportedContentTypes.contains(where: {
                $0.conforms(to: .movie) || $0.conforms(to: .mpeg4Movie) || $0.conforms(to: .quickTimeMovie)
            })
            if isVideo {
                if let movie = try? await item.loadTransferable(type: MovieFile.self) {
                    videos.append(movie.url)
                }
                continue
            }
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                images.append(image)
            }
        }

        if !videos.isEmpty {
            guard canUseScreenRec, license.consumeScreenRecQuota() else {
                await MainActor.run {
                    onScreenRecPaywall?()
                }
                return
            }
            await MainActor.run {
                // 熔断期丢弃误选图片，只走录屏管线
                stitchJob = StitchJob(
                    images: StitchFeatureFlags.screenshotStitchEnabled ? images : [],
                    videoURLs: videos
                )
            }
            return
        }

        // v7.11：截图拼接入口熔断；引擎代码保留，恢复时打开 StitchFeatureFlags 即可
        guard StitchFeatureFlags.screenshotStitchEnabled else {
            await MainActor.run {
                flash(String(localized: "compose.stitch.shotsDisabledToast"))
            }
            return
        }

        if images.count < 2 {
            await MainActor.run {
                flash(String(localized: "compose.stitch.needMoreToast"))
            }
            return
        }

        await MainActor.run {
            stitchJob = StitchJob(images: images, videoURLs: [])
        }
    }

    /// 录屏扩展已拼好 PNG：直接进附件，不走 StitchFlowView（否则大图同步解码会卡在「分析素材」）
    private func consumeBroadcast(_ url: URL) {
        incomingBroadcastURL = nil

        let ext = url.pathExtension.lowercased()
        // 实验期关键帧 / MP4：丢弃并提示重录
        var isDir: ObjCBool = false
        let isFrameSession =
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            && isDir.boolValue
        if isFrameSession || ext == "mp4" || ext == "mov" || ext == "m4v" {
            try? FileManager.default.removeItem(at: url)
            BroadcastInbox.clearPendingMarker()
            BroadcastInbox.clearLastError()
            BroadcastInbox.purgeObsoleteArtifacts()
            flash("实时录屏已恢复边录边拼，请重新录制一段")
            return
        }

        guard ext == "png" else {
            BroadcastInbox.clearPendingMarker()
            flash("未识别的录屏结果，请重新录制")
            return
        }

        guard !isImportingBroadcast else { return }
        isImportingBroadcast = true

        let meta = String(localized: "stitch.attach.metaVideo")
        Task {
            do {
                let attachment = try await Task.detached(priority: .userInitiated) {
                    try Self.materializeBroadcastPNG(at: url, meta: meta)
                }.value
                await MainActor.run {
                    isImportingBroadcast = false
                    BroadcastInbox.clearPendingMarker()
                    BroadcastInbox.clearLastError()
                    if appendLong(attachment) {
                        flash(String(localized: "stitch.toast.attached"))
                    }
                }
            } catch {
                await MainActor.run {
                    isImportingBroadcast = false
                    let detail = BroadcastInbox.lastErrorMessage()
                        ?? error.localizedDescription
                    flash(detail)
                    BroadcastInbox.clearPendingMarker()
                }
            }
        }
    }

    nonisolated private static func materializeBroadcastPNG(at url: URL, meta: String) throws -> StitchAttachment {
        // 优先按相对路径 move，避免 UIImage.pngData 重编码超长图
        let relative: String? = {
            if let pending = BroadcastInbox.peekPending(),
               pending.absoluteURL.path == url.path {
                return pending.relativePath
            }
            guard let base = AppGroup.containerURL?.standardizedFileURL.path else { return nil }
            let path = url.standardizedFileURL.path
            let prefix = base.hasSuffix("/") ? base : base + "/"
            guard path.hasPrefix(prefix) else { return nil }
            return String(path.dropFirst(prefix.count))
        }()

        let storedPath: String
        if let relative, !relative.isEmpty {
            storedPath = try ImageStore.promoteFromInbox(relativePath: relative)
        } else {
            storedPath = try ImageStore.promoteFile(from: url)
        }
        guard let image = ImageStore.load(relativePath: storedPath) else {
            throw ImageStore.StoreError.missingFile
        }
        return StitchAttachment(image: image, path: storedPath, meta: meta)
    }

    /// 用完即删 App Group 临时录屏/关键帧，避免占空间
    private func cleanupBroadcastArtifacts(_ job: StitchJob) {
        guard let root = BroadcastInbox.directory?.standardizedFileURL.path else { return }
        let prefix = root.hasSuffix("/") ? root : root + "/"
        var urls = job.videoURLs
        if let dir = job.frameDirectoryURL { urls.append(dir) }
        for url in urls {
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(prefix) else { continue }
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func appendShot(_ image: UIImage, label: String) {
        media.append(ComposeMediaItem(kind: .image(image), label: label))
    }

    @discardableResult
    private func appendLong(_ attachment: StitchAttachment) -> Bool {
        // 同一落盘路径不重复加入（防处理页回调重入）
        if media.contains(where: { $0.storedPath == attachment.path }) {
            return false
        }
        media.append(
            ComposeMediaItem(
                kind: .longImage(attachment.image, path: attachment.path, meta: attachment.meta),
                label: attachment.meta
            )
        )
        return true
    }

    private func flash(_ message: String) {
        withAnimation { toast = message }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            await MainActor.run { withAnimation { toast = nil } }
        }
    }
}

// MARK: - Preview

private struct ComposeImagePreview: View {
    let image: UIImage
    var onClose: () -> Void
    var onToast: ((String) -> Void)? = nil

    @State private var isSaving = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ScrollView {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
            }
            VStack {
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.18))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button {
                        Task { await saveToAlbum() }
                    } label: {
                        HStack(spacing: 6) {
                            if isSaving {
                                ProgressView()
                                    .tint(.white)
                                    .controlSize(.small)
                            }
                            Text("stitch.saveAlbum")
                                .font(AppTheme.sans(14, weight: .medium))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.18))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isSaving)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                Spacer()
            }
        }
    }

    private func saveToAlbum() async {
        isSaving = true
        defer { isSaving = false }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            onToast?(String(localized: "stitch.toast.photoDenied"))
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
            onToast?(String(localized: "stitch.toast.saved"))
        } catch {
            onToast?(error.localizedDescription)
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
