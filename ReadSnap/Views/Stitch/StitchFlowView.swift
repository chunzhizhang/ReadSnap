//
//  StitchFlowView.swift
//  ReadSnap — 拼长图处理页 + 结果页（全屏）
//

import SwiftUI
import SwiftData
import Photos
import ReadSnapKit
import ReadSnapStitch
import ReadSnapShareSupport

struct StitchFlowView: View {
    let job: StitchJob
    var onClose: () -> Void
    var onFreeLimitReached: (() -> Void)? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(LicenseStore.self) private var license

    @State private var phase: Phase = .processing
    @State private var progress: Double = 0
    @State private var stageTitle = String(localized: "stitch.stage.analyze")
    @State private var stageDesc = String(localized: "stitch.stage.analyzeDesc")
    @State private var result: StitchResult?
    @State private var previewIndex = 0
    @State private var errorMessage: String?
    @State private var toast: String?
    @State private var isExtracting = false
    @State private var shareURL: URL?

    private enum Phase {
        case processing
        case result
        case failed
    }

    var body: some View {
        ZStack {
            AppTheme.listBackground.ignoresSafeArea()

            switch phase {
            case .processing:
                processBody
            case .result:
                if let result {
                    resultBody(result)
                }
            case .failed:
                failedBody
            }
        }
        .task { await runJob() }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(AppTheme.sans(13))
                    .foregroundStyle(AppTheme.cream)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(AppTheme.ink.opacity(0.88))
                    .clipShape(Capsule())
                    .padding(.bottom, 28)
                    .transition(.opacity)
            }
        }
        .sheet(item: Binding(
            get: { shareURL.map { ShareItem(url: $0) } },
            set: { shareURL = $0?.url }
        )) { item in
            ActivityView(items: [item.url])
        }
    }

    private var processBody: some View {
        VStack(spacing: 0) {
            topBar(title: String(localized: "stitch.processing"), showClose: true)
            Spacer()
            VStack(spacing: 18) {
                stitchStrips
                Text(stageTitle)
                    .font(AppTheme.sans(18, weight: .semibold))
                    .foregroundStyle(AppTheme.ink)
                Text(stageDesc)
                    .font(AppTheme.sans(13))
                    .foregroundStyle(AppTheme.inkMuted)
                ProgressView(value: progress)
                    .tint(AppTheme.premiumGold)
                    .padding(.horizontal, 48)
                    .padding(.top, 8)
            }
            Spacer()
        }
    }

    private var stitchStrips: some View {
        HStack(spacing: 6) {
            ForEach(0..<5, id: \.self) { i in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(i == 2 ? AppTheme.premiumGold : Color(hex: 0xE8E4D8))
                    .frame(width: 28, height: CGFloat(36 + i * 8))
                    .offset(y: i == 2 ? -6 : 0)
            }
        }
        .frame(height: 80)
    }

    private func resultBody(_ result: StitchResult) -> some View {
        // 录屏结果始终一张长图；相册多截图断链时才显示分段 chip
        let showSegments = !result.meta.fromVideo && result.segments.count > 1
        let shown: CGImage = {
            if showSegments {
                let idx = min(previewIndex, result.segments.count - 1)
                return result.segments[idx]
            }
            return result.image
        }()

        return VStack(spacing: 0) {
            topBar(title: String(localized: "stitch.done"), showClose: true)
            Text(metaLine(result.meta))
                .font(AppTheme.sans(11))
                .foregroundStyle(AppTheme.inkMuted)
                .padding(.top, 4)

            if showSegments {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(0..<result.segments.count, id: \.self) { i in
                            Button {
                                previewIndex = i
                            } label: {
                                Text(String(localized: "stitch.segment \(i + 1)"))
                                    .font(AppTheme.sans(12, weight: .medium))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .foregroundStyle(previewIndex == i ? AppTheme.premiumGold : AppTheme.inkMuted)
                                    .background(
                                        Capsule()
                                            .fill(previewIndex == i ? AppTheme.premiumGoldFill : Color.white)
                                    )
                                    .overlay(
                                        Capsule()
                                            .stroke(
                                                previewIndex == i ? AppTheme.premiumGoldStroke : AppTheme.buttonBorder,
                                                lineWidth: 1
                                            )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.top, 10)
            }

            ScrollView {
                Image(decorative: shown, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(18)
            }

            Text("stitch.previewHint")
                .font(AppTheme.sans(11))
                .foregroundStyle(AppTheme.inkMuted)
                .padding(.bottom, 8)

            VStack(spacing: 10) {
                Button {
                    Task { await extractToNote(result.image) }
                } label: {
                    HStack {
                        if isExtracting { ProgressView().tint(AppTheme.cream) }
                        Text("stitch.extract")
                    }
                    .font(AppTheme.sans(15, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(AppTheme.cream)
                    .background(AppTheme.premiumGold)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isExtracting)

                HStack(spacing: 10) {
                    Button {
                        Task { await saveToPhotos(result.image) }
                    } label: {
                        Text("stitch.saveAlbum")
                            .font(AppTheme.sans(14))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .foregroundStyle(AppTheme.ink)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(AppTheme.buttonBorder, lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await prepareShare(result.image) }
                    } label: {
                        Text("stitch.share")
                            .font(AppTheme.sans(14))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .foregroundStyle(AppTheme.ink)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(AppTheme.buttonBorder, lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 28)
        }
    }

    private var failedBody: some View {
        VStack(spacing: 16) {
            topBar(title: String(localized: "stitch.failed"), showClose: true)
            Spacer()
            Text(errorMessage ?? String(localized: "stitch.failedGeneric"))
                .font(AppTheme.sans(15))
                .foregroundStyle(AppTheme.ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            Button(action: onClose) {
                Text("detail.done")
                    .font(AppTheme.sans(15))
                    .padding(.horizontal, 28)
                    .padding(.vertical, 12)
                    .foregroundStyle(AppTheme.cream)
                    .background(AppTheme.ink)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            Spacer()
        }
    }

    private func topBar(title: String, showClose: Bool) -> some View {
        HStack {
            if showClose {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AppTheme.inkSecondary)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
            } else {
                Color.clear.frame(width: 36, height: 36)
            }
            Spacer()
            Text(title)
                .font(AppTheme.sans(16, weight: .semibold))
                .foregroundStyle(AppTheme.ink)
            Spacer()
            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private func metaLine(_ meta: StitchMeta) -> String {
        let size = "\(meta.outputWidth) × \(meta.outputHeight)"
        if meta.fromVideo {
            return "\(size) · \(String(localized: "stitch.meta.fromVideo"))"
        }
        var line = "\(size) · \(String(localized: "stitch.meta.fromShots \(meta.inputCount)"))"
        if meta.segmentCount > 1 {
            line += " · \(String(localized: "stitch.meta.segments \(meta.segmentCount)"))"
        }
        return line
    }

    // MARK: - Pipeline

    private func runJob() async {
        do {
            // Broadcast 实时产物：直接进结果页
            if let url = job.readyPNGURL,
               let provider = CGDataProvider(url: url as CFURL),
               let cg = CGImage(pngDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) {
                let ready = StitchResult(
                    image: cg,
                    segments: [cg],
                    meta: StitchMeta(
                        inputCount: 1,
                        segmentCount: 1,
                        outputWidth: cg.width,
                        outputHeight: cg.height,
                        fromVideo: true
                    )
                )
                _ = try? ImageStore.savePNG(cg)
                await MainActor.run {
                    result = ready
                    previewIndex = 0
                    phase = .result
                    flashToast(String(localized: "stitch.toast.done"))
                }
                return
            }

            var frames: [CGImage] = []
            let fromVideo = job.usesScreenRecording

            if fromVideo {
                stageTitle = String(localized: "stitch.stage.video")
                stageDesc = String(localized: "stitch.stage.videoDesc")
                for (idx, url) in job.videoURLs.enumerated() {
                    let extracted = try await VideoFrameExtractor.frames(from: url) { p in
                        Task { @MainActor in
                            progress = (Double(idx) + p) / Double(max(job.videoURLs.count, 1)) * 0.45
                        }
                    }
                    frames.append(contentsOf: extracted)
                }
            }

            for image in job.images {
                if let cg = image.cgImage {
                    frames.append(cg)
                } else if let cg = image.normalizedCGImage() {
                    frames.append(cg)
                }
            }

            guard frames.count >= 2 else {
                throw StitchError.tooFewImages
            }

            stageTitle = String(localized: "stitch.stage.align")
            stageDesc = String(localized: "stitch.stage.alignDesc")

            let stitched = try await StitchEngine.stitch(
                images: frames,
                fromVideo: fromVideo
            ) { p in
                Task { @MainActor in
                    progress = 0.45 + p * 0.55
                    if p > 0.7 {
                        stageTitle = String(localized: "stitch.stage.render")
                        stageDesc = String(localized: "stitch.stage.renderDesc")
                    }
                }
            }

            // 落盘到 App Group，便于后续提取/分享
            _ = try? ImageStore.savePNG(stitched.image)

            await MainActor.run {
                result = stitched
                previewIndex = 0
                phase = .result
                flashToast(String(localized: "stitch.toast.done"))
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                phase = .failed
            }
        }
    }

    @MainActor
    private func extractToNote(_ image: CGImage) async {
        let countable = ShareInboxProcessor.countableNoteCount(in: modelContext)
        guard license.canCreateNote(currentCount: countable) else {
            onClose()
            onFreeLimitReached?()
            return
        }

        isExtracting = true
        defer { isExtracting = false }

        do {
            let ui = UIImage(cgImage: image)
            // OCR 在后台跑；长图分块可能较久，按钮上已有 ProgressView
            let text = try await OCRService.recognize(image: ui)
            let path = try ImageStore.savePNG(ui)
            let note = Note(
                title: nil,
                sourceText: text,
                images: [path],
                tags: ["截图"],
                source: "截图"
            )
            modelContext.insert(note)
            try? modelContext.save()
            license.updateCachedNoteCount(
                ShareInboxProcessor.countableNoteCount(in: modelContext)
            )
            flashToast(String(localized: "stitch.toast.extracted"))
            try? await Task.sleep(nanoseconds: 450_000_000)
            // 先关掉全屏页，再删教程，避免底层列表仍持有已删除 Note 时读 tags 崩溃
            onClose()
            await Task.yield()
            try? await Task.sleep(nanoseconds: 150_000_000)
            Note.dismissTutorials(in: modelContext)
        } catch {
            flashToast(String(localized: "stitch.toast.ocrFail"))
        }
    }

    private func saveToPhotos(_ image: CGImage) async {
        let ui = UIImage(cgImage: image)
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            flashToast(String(localized: "stitch.toast.photoDenied"))
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: ui)
            }
            flashToast(String(localized: "stitch.toast.saved"))
        } catch {
            flashToast(error.localizedDescription)
        }
    }

    private func prepareShare(_ image: CGImage) async {
        let ui = UIImage(cgImage: image)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ReadSnap-Stitch-\(UUID().uuidString).png")
        guard let data = ui.pngData() else { return }
        do {
            try data.write(to: url)
            shareURL = url
        } catch {
            flashToast(error.localizedDescription)
        }
    }

    private func flashToast(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            await MainActor.run {
                withAnimation { toast = nil }
            }
        }
    }
}

private struct ShareItem: Identifiable {
    let url: URL
    var id: String { url.path }
}

private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private extension UIImage {
    func normalizedCGImage() -> CGImage? {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let img = renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
        return img.cgImage
    }
}
