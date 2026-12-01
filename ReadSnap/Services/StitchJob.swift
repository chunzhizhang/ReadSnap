import UIKit
import Foundation
import CoreGraphics

/// 收集页交给处理页的一次拼接任务
struct StitchJob: Identifiable, Equatable {
    let id: UUID
    /// 相册截图（按选择顺序）
    let images: [UIImage]
    /// 录屏视频（相册导入）
    let videoURLs: [URL]
    /// Broadcast 已拼好的 PNG（跳过处理，直接进结果页）
    let readyPNGURL: URL?

    init(
        id: UUID = UUID(),
        images: [UIImage] = [],
        videoURLs: [URL] = [],
        readyPNGURL: URL? = nil
    ) {
        self.id = id
        self.images = images
        self.videoURLs = videoURLs
        self.readyPNGURL = readyPNGURL
    }

    var usesScreenRecording: Bool { !videoURLs.isEmpty || readyPNGURL != nil }
    var isReadyResult: Bool { readyPNGURL != nil }

    static func == (lhs: StitchJob, rhs: StitchJob) -> Bool { lhs.id == rhs.id }
}

struct ComposeMediaItem: Identifiable {
    enum Kind {
        case image(UIImage)
        case video(URL)
    }

    let id: UUID
    let kind: Kind
    let label: String

    init(id: UUID = UUID(), kind: Kind, label: String) {
        self.id = id
        self.kind = kind
        self.label = label
    }

    var isVideo: Bool {
        if case .video = kind { return true }
        return false
    }
}
