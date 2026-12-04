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
        guard LicenseGate.canUseScreenRec, LicenseGate.consumeScreenRecQuota() else {
            let err = NSError(
                domain: "chunzhi-zhang.ReadSnap.BroadcastUpload",
                code: 402,
                userInfo: [
                    NSLocalizedDescriptionKey: String(
                        localized: "broadcast.error.quotaExhausted",
                        defaultValue: "今日 3 次录屏转长图额度已用完（实时与导入共用），请明天再试。"
                    )
                ]
            )
            // 额度用尽：只记错误提示，不再引导「升级不限次」（试用结束后高级版同样每日 3 次）
            let defaults = AppGroup.sharedDefaults
            defaults.set(
                err.localizedDescription,
                forKey: BroadcastInbox.lastErrorKey
            )
            defaults.synchronize()
            finishBroadcastWithError(err)
            return
        }
        BroadcastInbox.clearPendingMarker()
        BroadcastInbox.clearLastError()
        BroadcastInbox.purgeObsoleteArtifacts()
        session = LiveStitchSession()
        frameIndex = 0
    }

    override func broadcastPaused() {}
    override func broadcastResumed() {}

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with sampleBufferType: RPSampleBufferType) {
        guard sampleBufferType == .video, let session else { return }
        frameIndex += 1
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
            let defaults = AppGroup.sharedDefaults
            defaults.set(error.localizedDescription, forKey: BroadcastInbox.lastErrorKey)
            defaults.synchronize()
            CFNotificationCenterPostNotification(
                CFNotificationCenterGetDarwinNotifyCenter(),
                CFNotificationName(rawValue: BroadcastInbox.darwinNotificationName),
                nil,
                nil,
                true
            )
        }
    }

    // MARK: - CMSampleBuffer → CGImage

    private func makeCGImage(from sampleBuffer: CMSampleBuffer) -> CGImage? {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return nil }
        var image = CIImage(cvPixelBuffer: pixelBuffer)

        if let orientation = orientation(from: sampleBuffer) {
            image = image.oriented(forExifOrientation: Int32(orientation.rawValue))
        }

        let e0 = image.extent
        if e0.origin != .zero {
            image = image.transformed(
                by: CGAffineTransform(translationX: -e0.origin.x, y: -e0.origin.y)
            )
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
        return CGImagePropertyOrientation(rawValue: attachment.uint32Value)
    }
}
