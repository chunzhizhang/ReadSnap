import ReplayKit
import CoreMedia
import CoreImage
import CoreGraphics
import QuartzCore
import ReadSnapShareSupport
import ReadSnapStitch

/// 控制中心 / App 内 Broadcast Picker 共用的上传扩展：边录边拼长图
final class SampleHandler: RPBroadcastSampleHandler {
    private var session: LiveStitchSession?
    private let ciContext = CIContext(options: [.cacheIntermediates: false, .useSoftwareRenderer: false])
    private var frameIndex = 0

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        // 配额：试用 / 高级版才允许；否则立刻结束并提示
        guard LicenseGate.canUseScreenRec else {
            let err = NSError(
                domain: "chunzhi-zhang.ReadSnap.BroadcastUpload",
                code: 402,
                userInfo: [
                    NSLocalizedDescriptionKey: String(
                        localized: "broadcast.error.premiumRequired",
                        defaultValue: "录屏转长图是高级版功能，请先升级或在试用期内使用。"
                    )
                ]
            )
            finishBroadcastWithError(err)
            return
        }
        session = LiveStitchSession()
        frameIndex = 0
    }

    override func broadcastPaused() {}
    override func broadcastResumed() {}

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video, let session else { return }
        frameIndex += 1
        // 先粗跳帧，再交给 session 做去重/降频
        if frameIndex % 2 != 0 { return }

        guard let cg = makeCGImage(from: sampleBuffer) else { return }
        let now = CACurrentMediaTime()
        guard session.shouldKeep(cg, now: now) else { return }
        session.ingest(cg, now: now)
    }

    override func broadcastFinished() {
        defer { session = nil }
        guard let session else { return }
        do {
            let image = try session.finish()
            _ = try BroadcastInbox.publishPNG(image)
        } catch {
            // 结束时失败不抛给系统（用户已停录）；主 App 无结果可提示
            let defaults = AppGroup.sharedDefaults
            defaults.set(error.localizedDescription, forKey: "broadcast.lastError")
            defaults.synchronize()
        }
    }

    // MARK: - CMSampleBuffer → CGImage

    private func makeCGImage(from sampleBuffer: CMSampleBuffer) -> CGImage? {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return nil }
        var image = CIImage(cvPixelBuffer: pixelBuffer)

        if let orientation = orientation(from: sampleBuffer) {
            image = image.oriented(forExifOrientation: Int32(orientation.rawValue))
        }

        let extent = image.extent.integral
        guard extent.width > 2, extent.height > 2 else { return nil }
        return ciContext.createCGImage(image, from: extent)
    }

    private func orientation(from sampleBuffer: CMSampleBuffer) -> CGImagePropertyOrientation? {
        guard let attachment = CMGetAttachment(
            sampleBuffer,
            key: RPVideoSampleOrientationKey as CFString,
            attachmentModeOut: nil
        ) as? NSNumber
        else { return nil }
        // ReplayKit 给的是 CGImagePropertyOrientation raw value
        return CGImagePropertyOrientation(rawValue: attachment.uint32Value)
    }
}
