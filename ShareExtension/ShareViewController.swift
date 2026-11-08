import UIKit
import SwiftUI
import UniformTypeIdentifiers
import ReadSnapShareSupport

/// 轻量 Share Extension：只接收 → 写入 App Group → 立刻关闭。
/// 禁止 OCR / 压缩 / SwiftData。
final class ShareViewController: UIViewController {
    private var hosting: UIHostingController<ShareRootView>?
    private var payload: PendingPayload = .loading
    private var isSaving = false

    private enum PendingPayload {
        case loading
        case text(String, host: String?)
        case image(Data, ext: String, preview: UIImage, host: String?)
        case failed(String)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.18)
        render()
        Task { await loadSharedContent() }
    }

    // MARK: - UI

    private func render() {
        let preview: SharePanelView.Preview
        switch payload {
        case .loading:
            preview = .loading
        case .failed(let message):
            preview = .failed(message)
        case .text(let text, _):
            preview = .text(text)
        case .image(_, _, let image, _):
            preview = .image(image)
        }

        let root = ShareRootView(
            preview: preview,
            isSaving: isSaving,
            onSave: { [weak self] in self?.saveAndClose() },
            onCancel: { [weak self] in self?.cancel() }
        )

        if let hosting {
            hosting.rootView = root
        } else {
            let host = UIHostingController(rootView: root)
            host.view.backgroundColor = .clear
            addChild(host)
            view.addSubview(host.view)
            host.view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                host.view.topAnchor.constraint(equalTo: view.topAnchor),
                host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            ])
            host.didMove(toParent: self)
            hosting = host
        }
    }

    // MARK: - Load (no OCR)

    private func loadSharedContent() async {
        let host = guessHostName()
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            payload = .failed("没有可保存的内容")
            await MainActor.run { render() }
            return
        }

        for item in items {
            guard let attachments = item.attachments else { continue }
            for provider in attachments {
                if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
                    || provider.hasItemConformingToTypeIdentifier(UTType.jpeg.identifier)
                    || provider.hasItemConformingToTypeIdentifier(UTType.png.identifier) {
                    if let loaded = await loadImageData(from: provider) {
                        // 缩略图仅用于 UI 预览；入库用原始 Data，避免二次压缩
                        let preview = UIImage(data: loaded.data) ?? UIImage()
                        payload = .image(loaded.data, ext: loaded.ext, preview: preview, host: host)
                        await MainActor.run { render() }
                        return
                    }
                }

                if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier)
                    || provider.hasItemConformingToTypeIdentifier(UTType.text.identifier)
                    || provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier) {
                    if let text = await loadText(from: provider)?
                        .trimmingCharacters(in: .whitespacesAndNewlines),
                       !text.isEmpty {
                        payload = .text(text, host: host)
                        await MainActor.run { render() }
                        return
                    }
                }
            }
        }

        payload = .failed("暂不支持该类型的分享内容")
        await MainActor.run { render() }
    }

    private func loadImageData(from provider: NSItemProvider) async -> (data: Data, ext: String)? {
        await withCheckedContinuation { continuation in
            let type: String
            let ext: String
            if provider.hasItemConformingToTypeIdentifier(UTType.jpeg.identifier) {
                type = UTType.jpeg.identifier; ext = "jpg"
            } else if provider.hasItemConformingToTypeIdentifier(UTType.png.identifier) {
                type = UTType.png.identifier; ext = "png"
            } else {
                type = UTType.image.identifier; ext = "jpg"
            }

            provider.loadItem(forTypeIdentifier: type, options: nil) { item, _ in
                let data: Data?
                if let d = item as? Data {
                    data = d
                } else if let url = item as? URL, let d = try? Data(contentsOf: url, options: [.mappedIfSafe]) {
                    data = d
                } else if let image = item as? UIImage {
                    // 宿主只给了 UIImage 时才编码一次；优先 jpeg 原数据路径
                    data = image.jpegData(compressionQuality: 0.92)
                } else {
                    data = nil
                }
                if let data {
                    continuation.resume(returning: (data, ext))
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private func loadText(from provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            let type: String
            if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                type = UTType.plainText.identifier
            } else if provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier) {
                type = UTType.utf8PlainText.identifier
            } else {
                type = UTType.text.identifier
            }
            provider.loadItem(forTypeIdentifier: type, options: nil) { item, _ in
                if let s = item as? String {
                    continuation.resume(returning: s)
                } else if let data = item as? Data, let s = String(data: data, encoding: .utf8) {
                    continuation.resume(returning: s)
                } else if let attr = item as? NSAttributedString {
                    continuation.resume(returning: attr.string)
                } else {
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private func guessHostName() -> String? {
        if let title = (extensionContext?.inputItems.first as? NSExtensionItem)?.attributedTitle?.string,
           !title.isEmpty {
            return title
        }
        return nil
    }

    // MARK: - Save / Close

    private func saveAndClose() {
        guard !isSaving else { return }
        isSaving = true
        render()

        do {
            switch payload {
            case .text(let text, let host):
                try ShareInbox.enqueueText(text, hostAppName: host)
            case .image(let data, let ext, _, let host):
                try ShareInbox.enqueueImageData(data, fileExtension: ext, hostAppName: host)
            default:
                isSaving = false
                render()
                return
            }
            complete()
        } catch {
            isSaving = false
            payload = .failed("写入共享容器失败：\(error.localizedDescription)")
            render()
        }
    }

    private func cancel() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    private func complete() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}

// MARK: - Root

private struct ShareRootView: View {
    let preview: SharePanelView.Preview
    var isSaving: Bool
    var onSave: () -> Void
    var onCancel: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(perform: onCancel)

            SharePanelView(
                preview: preview,
                isSaving: isSaving,
                onSave: onSave,
                onCancel: onCancel
            )
        }
        .ignoresSafeArea()
    }
}
