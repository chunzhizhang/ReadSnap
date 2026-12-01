import UIKit
import Foundation

/// 收集页交给处理页的一次拼接任务
struct StitchJob: Identifiable, Equatable {
    let id: UUID
    /// 相册截图（按选择顺序）
    let images: [UIImage]
    /// 录屏视频（与 images 二选一为主；也可混合：先抽帧再与截图合并——本轮视频优先单独处理）
    let videoURLs: [URL]

    init(id: UUID = UUID(), images: [UIImage] = [], videoURLs: [URL] = []) {
        self.id = id
        self.images = images
        self.videoURLs = videoURLs
    }

    var usesScreenRecording: Bool { !videoURLs.isEmpty }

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
