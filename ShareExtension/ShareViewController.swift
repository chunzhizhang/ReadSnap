import UIKit
import SwiftUI
import UniformTypeIdentifiers
import SwiftData
import ShiguangKit

final class ShareViewController: UIViewController {
    private var hostingController: UIHostingController<CapturePanelRoot>?
    private var model: CapturePanelModel?
    private var container: ModelContainer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.18)

        do {
            let container = try Persistence.makeContainer()
            self.container = container
            let model = CapturePanelModel(container: container)
            self.model = model

            let root = CapturePanelRoot(
                model: model,
                onClose: { [weak self] in self?.cancel() },
                onDone: { [weak self] in self?.complete() }
            )
            let host = UIHostingController(rootView: root)
            host.view.backgroundColor = .clear
            addChild(host)
            view.addSubview(host.view)
            host.view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                host.view.topAnchor.constraint(equalTo: view.topAnchor),
                host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
            host.didMove(toParent: self)
            hostingController = host

            Task { await loadSharedContent(into: model) }
        } catch {
            presentErrorAndClose("无法打开共享存储：\(error.localizedDescription)")
        }

        let tap = UITapGestureRecognizer(target: self, action: #selector(backgroundTapped(_:)))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
    }

    @objc private func backgroundTapped(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: view)
        // 点到面板上方半透明区域视为放弃
        if let panel = hostingController?.view.subviews.first(where: { $0.accessibilityIdentifier == "capture-panel" }) {
            if !panel.frame.contains(point) && point.y < view.bounds.height * 0.55 {
                cancel()
            }
        }
    }

    private func loadSharedContent(into model: CapturePanelModel) async {
        let hostBundle = extensionContext?.inputItems
        _ = hostBundle
        let hostAppName = (extensionContext?.inputItems.first as? NSExtensionItem)?.attributedContentText?.string
        // 尝试从 NSExtensionItem 附件取内容；宿主名用受限信息兜底
        let bundleHint: String? = nil
        let appNameHint = guessHostName() ?? hostAppName

        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            presentErrorAndClose("没有可保存的内容")
            return
        }

        for item in items {
            guard let attachments = item.attachments else { continue }
            for provider in attachments {
                if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
                    || provider.hasItemConformingToTypeIdentifier(UTType.jpeg.identifier)
                    || provider.hasItemConformingToTypeIdentifier(UTType.png.identifier) {
                    if let image = await loadImage(from: provider) {
                        await MainActor.run {
                            model.configureImage(image, hostBundleID: bundleHint, hostAppName: appNameHint)
                        }
                        return
                    }
                }

                if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier)
                    || provider.hasItemConformingToTypeIdentifier(UTType.text.identifier)
                    || provider.hasItemConformingToTypeIdentifier(UTType.utf8PlainText.identifier) {
                    if let text = await loadText(from: provider), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        await MainActor.run {
                            model.configureText(text, hostBundleID: bundleHint, hostAppName: appNameHint)
                        }
                        return
                    }
                }

                // URL 分享：取绝对字符串作为文本
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    if let url = await loadURL(from: provider) {
                        await MainActor.run {
                            model.configureText(url.absoluteString, hostBundleID: bundleHint, hostAppName: appNameHint)
                        }
                        return
                    }
                }
            }
        }

        presentErrorAndClose("暂不支持该类型的分享内容")
    }

    private func loadImage(from provider: NSItemProvider) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let type: String
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                type = UTType.image.identifier
            } else if provider.hasItemConformingToTypeIdentifier(UTType.jpeg.identifier) {
                type = UTType.jpeg.identifier
            } else {
                type = UTType.png.identifier
            }
            provider.loadItem(forTypeIdentifier: type, options: nil) { item, _ in
                let image: UIImage?
                if let img = item as? UIImage {
                    image = img
                } else if let data = item as? Data {
                    image = UIImage(data: data)
                } else if let url = item as? URL, let data = try? Data(contentsOf: url) {
                    image = UIImage(data: data)
                } else {
                    image = nil
                }
                continuation.resume(returning: image)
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

    private func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                continuation.resume(returning: item as? URL)
            }
        }
    }

    private func guessHostName() -> String? {
        // Share Extension 拿不到完整宿主 bundle；部分系统会在输入项里带标题
        if let title = (extensionContext?.inputItems.first as? NSExtensionItem)?.attributedTitle?.string,
           !title.isEmpty {
            return title
        }
        return nil
    }

    private func cancel() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    private func complete() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    private func presentErrorAndClose(_ message: String) {
        let alert = UIAlertController(title: "拾光", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default) { [weak self] _ in
            self?.cancel()
        })
        present(alert, animated: true)
    }
}

// MARK: - SwiftUI root（贴底面板）

struct CapturePanelRoot: View {
    @Bindable var model: CapturePanelModel
    var onClose: () -> Void
    var onDone: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { onClose() }

            CapturePanelView(model: model, onClose: onClose, onDone: onDone)
                .accessibilityIdentifier("capture-panel")
                .padding(.horizontal, 0)
        }
        .ignoresSafeArea()
    }
}
