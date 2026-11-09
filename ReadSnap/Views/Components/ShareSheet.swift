//
//  ShareSheet.swift
//  ReadSnap
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers
import LinkPresentation

/// 用 UIKit 直接 present 系统分享，避免 SwiftUI `.sheet` + detent 把
/// `UIActivityViewController` 裁成「只有 X / 空白占位」的状态。
enum SharePresenter {
    @MainActor
    static func present(fileURL: URL, completion: (() -> Void)? = nil) {
        present(fileURLs: [fileURL], completion: completion)
    }

    @MainActor
    static func present(fileURLs: [URL], completion: (() -> Void)? = nil) {
        let existing = fileURLs.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !existing.isEmpty else {
            print("[Share] no files to share")
            completion?()
            return
        }

        let items: [Any] = existing.map { ExportFileActivityItem(url: $0) }
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        vc.completionWithItemsHandler = { _, _, _, _ in
            completion?()
        }

        guard let host = topViewController() else {
            print("[Share] no host view controller")
            completion?()
            return
        }

        if let pop = vc.popoverPresentationController {
            pop.sourceView = host.view
            pop.sourceRect = CGRect(
                x: host.view.bounds.midX,
                y: host.view.bounds.midY,
                width: 1,
                height: 1
            )
            pop.permittedArrowDirections = []
        }

        host.present(vc, animated: true)
    }

    @MainActor
    private static func topViewController(
        base: UIViewController? = nil
    ) -> UIViewController? {
        let root: UIViewController? = {
            if let base { return base }
            let scenes = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
            let window = scenes
                .flatMap(\.windows)
                .first(where: \.isKeyWindow)
                ?? scenes.first?.windows.first
            return window?.rootViewController
        }()

        if let nav = root as? UINavigationController {
            return topViewController(base: nav.visibleViewController)
        }
        if let tab = root as? UITabBarController {
            return topViewController(base: tab.selectedViewController)
        }
        if let presented = root?.presentedViewController {
            return topViewController(base: presented)
        }
        return root
    }
}

/// 导出文件的分享包装：提供正确文件名与 UTI，避免被当成纯文本
final class ExportFileActivityItem: NSObject, UIActivityItemSource {
    let url: URL

    init(url: URL) {
        self.url = url
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        url
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        itemForActivityType activityType: UIActivity.ActivityType?
    ) -> Any? {
        url
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        subjectForActivityType activityType: UIActivity.ActivityType?
    ) -> String {
        url.deletingPathExtension().lastPathComponent
    }

    func activityViewController(
        _ activityViewController: UIActivityViewController,
        dataTypeIdentifierForActivityType activityType: UIActivity.ActivityType?
    ) -> String {
        switch url.pathExtension.lowercased() {
        case "zip":
            return UTType.zip.identifier
        case "html", "htm":
            return UTType.html.identifier
        case "png":
            return UTType.png.identifier
        case "jpg", "jpeg":
            return UTType.jpeg.identifier
        case "md", "txt":
            return UTType.plainText.identifier
        default:
            return UTType.data.identifier
        }
    }

    func activityViewControllerLinkMetadata(
        _ activityViewController: UIActivityViewController
    ) -> LPLinkMetadata? {
        let meta = LPLinkMetadata()
        meta.originalURL = url
        meta.url = url
        meta.title = url.lastPathComponent
        if let icon = UIImage(systemName: thumbnailSystemName) {
            meta.imageProvider = NSItemProvider(object: icon)
        }
        return meta
    }

    private var thumbnailSystemName: String {
        switch url.pathExtension.lowercased() {
        case "zip":
            return "doc.zipper"
        case "html", "htm":
            return "doc.richtext"
        case "png", "jpg", "jpeg":
            return "photo"
        default:
            return "doc"
        }
    }
}
