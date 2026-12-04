import CoreGraphics
import Foundation

public struct StitchOptions: Sendable {
    /// 固定栏检测失败时的顶部回退裁切比例
    public var topCropRatio: CGFloat
    /// 固定栏检测失败时的底部回退裁切比例
    public var bottomCropRatio: CGFloat
    /// 低于此相关分数则截图断链
    public var breakThreshold: Float
    /// 匹配用降采样最大宽度
    public var matchMaxWidth: Int
    /// 单次滚动追加占滚动区高度的上限
    public var maxOverlapRatio: CGFloat
    /// 行差低于此值视为「该行未变」（固定栏）
    public var chromeRowDiff: Float
    /// 录屏相邻帧单次 take 上限（占滚动区比）。相册视频默认 0.48；Broadcast 关键帧更疏，可提到 0.8+
    public var videoAdjacentCap: CGFloat

    public static let `default` = StitchOptions(
        topCropRatio: 0.08,
        bottomCropRatio: 0.05,
        breakThreshold: 0.55,
        matchMaxWidth: 280,
        maxOverlapRatio: 0.92,
        chromeRowDiff: 0.02,
        videoAdjacentCap: 0.48
    )

    public init(
        topCropRatio: CGFloat,
        bottomCropRatio: CGFloat,
        breakThreshold: Float,
        matchMaxWidth: Int,
        maxOverlapRatio: CGFloat,
        chromeRowDiff: Float = 0.02,
        videoAdjacentCap: CGFloat = 0.48
    ) {
        self.topCropRatio = topCropRatio
        self.bottomCropRatio = bottomCropRatio
        self.breakThreshold = breakThreshold
        self.matchMaxWidth = matchMaxWidth
        self.maxOverlapRatio = maxOverlapRatio
        self.chromeRowDiff = chromeRowDiff
        self.videoAdjacentCap = videoAdjacentCap
    }
}

/// 录屏滚动内容场景（自动粗分；不确定时默认正文笔记）。
public enum VideoScrollScene: String, Sendable, Equatable {
    /// 聊天气泡（灰底 + 左右泡体）
    case chat
    /// 白底正文 / 笔记 / 图文（默认兜底）
    case textBody
}

public struct StitchMeta: Sendable {
    public let inputCount: Int
    public let segmentCount: Int
    public let outputWidth: Int
    public let outputHeight: Int
    public let fromVideo: Bool
    /// 仅录屏路径有值；截图为 nil
    public let videoScene: VideoScrollScene?

    public init(
        inputCount: Int,
        segmentCount: Int,
        outputWidth: Int,
        outputHeight: Int,
        fromVideo: Bool = false,
        videoScene: VideoScrollScene? = nil
    ) {
        self.inputCount = inputCount
        self.segmentCount = segmentCount
        self.outputWidth = outputWidth
        self.outputHeight = outputHeight
        self.fromVideo = fromVideo
        self.videoScene = videoScene
    }
}

public struct StitchResult: @unchecked Sendable {
    public let image: CGImage
    public let segments: [CGImage]
    public let meta: StitchMeta

    public init(image: CGImage, segments: [CGImage], meta: StitchMeta) {
        self.image = image
        self.segments = segments
        self.meta = meta
    }
}

/// 拼长图功能开关。引擎代码保留；熔断期只关入口，恢复时改这里并接回 UI。
public enum StitchFeatureFlags: Sendable {
    /// v7.11：多张截图自动拼长图不首发（§10.3）。录屏导入 / 实时录屏不受影响。
    public static let screenshotStitchEnabled = false
}

public enum StitchError: Error, LocalizedError, Sendable, Equatable {
    case tooFewImages
    case invalidImage
    case concatFailed
    /// 重叠不足或匹配置信度低：宁可不产出，不输出可能拼漏的长图（§10.3 失败防线）
    case unreliableMatch

    public var errorDescription: String? {
        switch self {
        case .tooFewImages: "Need at least 2 frames"
        case .invalidImage: "Invalid image"
        case .concatFailed: "Failed to compose long image"
        case .unreliableMatch: "Unable to stitch reliably"
        }
    }
}
