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
        // 配额：试用/高级无限；免费版每日 3 次，用尽则结束并提示升级
        guard LicenseGate.canUseScreenRec, LicenseGate.consumeScreenRecQuota() else {
            let err = NSError(
                domain: "chunzhi-zhang.ReadSnap.BroadcastUpload",
                code: 402,
                userInfo: [
                    NSLocalizedDescriptionKey: String(
                        localized: "broadcast.error.quotaExhausted",
                        defaultValue: "今日 3 次免费录屏额度已用完。升级高级版可不限次边录边拼。"
                    )
                ]
            )
            LicenseGate.markPendingPaywall(.screenRec)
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
            // 结束时失败不抛给系统（用户已停录）；主 App 读 lastError 提示
            let defaults = AppGroup.sharedDefaults
            defaults.set(error.localizedDescription, forKey: BroadcastInbox.lastErrorKey)
            defaults.synchronize()
            // 仍通知主 App，便于弹出失败提示而不是干等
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
