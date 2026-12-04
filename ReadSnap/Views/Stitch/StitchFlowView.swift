//
//  StitchFlowView.swift
//  ReadSnap — 拼长图处理页；完成后以附件回编辑页（§10.1 v7.9）
//

import SwiftUI
import ImageIO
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
    @State private var debugDetail: String?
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
            if let debugDetail {
                Text(debugDetail)
                    .font(AppTheme.sans(12))
                    .foregroundStyle(AppTheme.inkMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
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
            let isBroadcastFrames = job.frameDirectoryURL != nil
            var loadedKeyframeCount = 0

            if let frameDir = job.frameDirectoryURL {
                stageTitle = String(localized: "stitch.stage.video")
                let urls = try BroadcastInbox.frameURLs(inSessionDirectory: frameDir)
                stageDesc = "关键帧 \(urls.count) 张 · 高质量拼接"
                guard urls.count >= 2 else {
                    debugDetail = "关键帧仅 \(urls.count) 张，无法拼接"
                    throw StitchError.tooFewImages
                }
                var loaded: [CGImage] = []
                for (idx, url) in urls.enumerated() {
                    guard let cg = Self.loadCGImage(at: url) else { continue }
                    loaded.append(cg)
                    let p = Double(idx + 1) / Double(max(urls.count, 1))
                    progress = p * 0.40
                }
                loadedKeyframeCount = loaded.count
                guard loaded.count >= 2 else {
                    debugDetail = "关键帧文件损坏或无法解码"
                    throw StitchError.tooFewImages
                }
                // ≤48 全用（保重叠）；更多再按时序抽到 48，对齐相册视频量级
                frames = Self.subsampleFrames(loaded, maxCount: 48)
                stageDesc = "已载入 \(loaded.count) 帧 · 选用 \(frames.count) 帧对齐"
                debugDetail = "关键帧诊断：载入\(loaded.count)→选用\(frames.count) · \(frames[0].width)×\(frames[0].height)"
            } else if fromVideo {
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

            // 录屏/关键帧禁止「单帧当长图」假成功（那就是用户看到的一屏残片）
            guard frames.count >= 2 else {
                if fromVideo {
                    debugDetail = "有效帧不足 2 张，请边录边滚动并多录几秒"
                }
                throw StitchError.tooFewImages
            }

            stageTitle = String(localized: "stitch.stage.align")
            let frameInfo = "\(frames.count)帧 · \(frames[0].width)×\(frames[0].height)"
            stageDesc = isBroadcastFrames
                ? "关键帧对齐中 · \(frameInfo)"
                : String(localized: "stitch.stage.alignDesc")
            if isBroadcastFrames, debugDetail == nil {
                debugDetail = "关键帧诊断：\(frameInfo)"
            }

            var options = StitchOptions.default
            if isBroadcastFrames {
                // 关键帧仍可能比相册密帧略疏
                options.videoAdjacentCap = 0.82
                options.maxOverlapRatio = 0.92
            }

            let stitched = try await StitchEngine.stitch(
                images: frames,
                options: options,
                fromVideo: fromVideo
            ) { p in
                Task { @MainActor in
                    progress = 0.45 + p * 0.55
                    if p > 0.7 {
                        stageTitle = String(localized: "stitch.stage.render")
                        stageDesc = isBroadcastFrames
                            ? "渲染长图 · \(frameInfo)"
                            : String(localized: "stitch.stage.renderDesc")
                    }
                }
            }

            // 几乎没变高 = 没接上滚动，禁止再交出「一屏」当成功
            if fromVideo {
                let firstH = frames[0].height
                let minGrow = max(120, firstH / 4)
                if stitched.image.height < firstH + minGrow {
                    let src = isBroadcastFrames
                        ? "关键帧载入\(loadedKeyframeCount)选用\(frames.count)"
                        : "视频抽帧\(frames.count)"
                    debugDetail =
                        "\(src)，但位移匹配失败（出图 \(stitched.image.height)px ≈ 单帧 \(firstH)px）。请放慢滚动，停顿后再继续也可以。"
                    throw StitchError.unreliableMatch
                }
            }

            let meta: String
            if isBroadcastFrames {
                meta = "实时录屏·关键帧\(loadedKeyframeCount)"
            } else if fromVideo {
                meta = String(localized: "stitch.attach.metaVideo")
            } else {
                meta = String(localized: "stitch.attach.metaShots \(job.images.count)")
            }

            let attachment = try materialize(stitched.image, meta: meta)
            deliverAttachment(attachment)
        } catch {
            if let stitchError = error as? StitchError, stitchError == .unreliableMatch {
                errorMessage = String(localized: "stitch.failedUnreliable")
                if debugDetail == nil {
                    debugDetail = "拼接未拉长画面。请删除 App 重装后重录，并确认出现「关键帧 N 张」。"
                }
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

    private static func loadCGImage(at url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    /// 按时序均匀抽到上限，保留首尾（对齐 VideoFrameExtractor 的密度策略）
    private static func subsampleFrames(_ frames: [CGImage], maxCount: Int) -> [CGImage] {
        guard frames.count > maxCount, maxCount >= 2 else { return frames }
        var indices: [Int] = []
        let last = frames.count - 1
        for i in 0..<maxCount {
            let idx = i == maxCount - 1 ? last : Int((Double(i) / Double(maxCount - 1)) * Double(last))
            if indices.last != idx { indices.append(idx) }
        }
        if indices.last != last { indices.append(last) }
        return indices.map { frames[$0] }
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
