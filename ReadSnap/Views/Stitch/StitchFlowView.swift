//
//  StitchFlowView.swift
//  ReadSnap — 拼长图处理页；完成后以附件回编辑页（§10.1 v7.9）
//

import SwiftUI
import ReadSnapKit
import ReadSnapStitch
import ReadSnapShareSupport

struct StitchFlowView: View {
    let job: StitchJob
    var onFinished: (StitchAttachment) -> Void
    var onClose: () -> Void

    @State private var phase: Phase = .processing
    @State private var progress: Double = 0
    @State private var stageTitle = String(localized: "stitch.stage.analyze")
    @State private var stageDesc = String(localized: "stitch.stage.analyzeDesc")
    @State private var errorMessage: String?
    @State private var didStart = false
    @State private var didFinish = false

    private enum Phase {
        case processing
        case failed
    }

    var body: some View {
        ZStack {
            AppTheme.listBackground.ignoresSafeArea()

            switch phase {
            case .processing:
                processBody
            case .failed:
                failedBody
            }
        }
        .task {
            // fullScreenCover 可能重建视图；避免 .task 重入导致双份附件
            guard !didStart else { return }
            didStart = true
            await runJob()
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

    // MARK: - Pipeline

    private func runJob() async {
        do {
            // 实时录屏主路径已在 ComposeSheet 直出附件；此处仅兜底，且禁止静默落到空帧死等
            if let url = job.readyPNGURL {
                stageTitle = String(localized: "stitch.stage.render")
                stageDesc = String(localized: "compose.broadcast.importing")
                progress = 0.2
                let attachment = try await Task.detached(priority: .userInitiated) {
                    let path = try ImageStore.promoteFile(from: url)
                    guard let image = ImageStore.load(relativePath: path) else {
                        throw StitchError.invalidImage
                    }
                    return StitchAttachment(
                        image: image,
                        path: path,
                        meta: String(localized: "stitch.attach.metaVideo")
                    )
                }.value
                progress = 1
                deliverAttachment(attachment)
                return
            }

            var frames: [CGImage] = []
            let fromVideo = job.usesScreenRecording

            if fromVideo {
                stageTitle = String(localized: "stitch.stage.video")
                stageDesc = String(localized: "stitch.stage.videoDesc")
                guard !job.videoURLs.isEmpty else {
                    throw StitchError.tooFewImages
                }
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

            guard frames.count >= 2 || (fromVideo && frames.count >= 1) else {
                throw StitchError.tooFewImages
            }

            // 单帧录屏：直接作为长图附件
            if frames.count == 1, let only = frames.first {
                let attachment = try materialize(
                    only,
                    meta: String(localized: "stitch.attach.metaVideo")
                )
                deliverAttachment(attachment)
                return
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

            let meta: String
            if fromVideo {
                meta = String(localized: "stitch.attach.metaVideo")
            } else {
                meta = String(localized: "stitch.attach.metaShots \(job.images.count)")
            }

            let attachment = try materialize(stitched.image, meta: meta)
            deliverAttachment(attachment)
        } catch {
            if let stitchError = error as? StitchError, stitchError == .unreliableMatch {
                errorMessage = String(localized: "stitch.failedUnreliable")
            } else {
                errorMessage = error.localizedDescription
            }
            phase = .failed
        }
    }

    private func deliverAttachment(_ attachment: StitchAttachment) {
        guard !didFinish else { return }
        didFinish = true
        onFinished(attachment)
        onClose()
    }

    /// 仅写入 App Group，不自动进系统相册（相册由用户在预览里手动保存）
    private func materialize(_ cg: CGImage, meta: String) throws -> StitchAttachment {
        let path = try ImageStore.savePNG(cg)
        let ui = UIImage(cgImage: cg)
        return StitchAttachment(image: ui, path: path, meta: meta)
    }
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
