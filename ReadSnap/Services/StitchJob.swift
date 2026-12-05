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
    /// Broadcast JPEG 关键帧目录（含 manifest.json）；主 App 喂 StitchEngine
    let frameDirectoryURL: URL?
    /// 旧版 Broadcast 已拼好的 PNG（跳过处理，直接附件化）
    let readyPNGURL: URL?

    init(
        id: UUID = UUID(),
        images: [UIImage] = [],
        videoURLs: [URL] = [],
        frameDirectoryURL: URL? = nil,
        readyPNGURL: URL? = nil
    ) {
        self.id = id
        self.images = images
        self.videoURLs = videoURLs
        self.frameDirectoryURL = frameDirectoryURL
        self.readyPNGURL = readyPNGURL
    }

    var usesScreenRecording: Bool {
        !videoURLs.isEmpty || frameDirectoryURL != nil || readyPNGURL != nil
    }
    var isReadyResult: Bool { readyPNGURL != nil }

    static func == (lhs: StitchJob, rhs: StitchJob) -> Bool { lhs.id == rhs.id }
}

/// 拼接完成后回到编辑页的长图附件（纯数据，允许在后台 Task 中构造）
nonisolated struct StitchAttachment: Identifiable, Equatable, @unchecked Sendable {
    let id: UUID
    let image: UIImage
    /// ImageStore 相对路径（已落盘）
    let path: String
    let meta: String

    nonisolated init(id: UUID = UUID(), image: UIImage, path: String, meta: String) {
        self.id = id
        self.image = image
        self.path = path
        self.meta = meta
    }

    nonisolated static func == (lhs: StitchAttachment, rhs: StitchAttachment) -> Bool { lhs.id == rhs.id }
}

struct ComposeMediaItem: Identifiable {
    enum Kind {
        case image(UIImage)
        /// 拼长图产物（已落盘，保存笔记时不 OCR）
        case longImage(UIImage, path: String, meta: String)
    }

    let id: UUID
    let kind: Kind
    let label: String

    init(id: UUID = UUID(), kind: Kind, label: String) {
        self.id = id
        self.kind = kind
        self.label = label
    }

    var isLongImage: Bool {
        if case .longImage = kind { return true }
        return false
    }

    var uiImage: UIImage? {
        switch kind {
        case .image(let img): return img
        case .longImage(let img, _, _): return img
        }
    }

    var storedPath: String? {
        if case .longImage(_, let path, _) = kind { return path }
        return nil
    }
}
