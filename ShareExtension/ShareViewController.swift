import UIKit
import SwiftUI
import UniformTypeIdentifiers
import ImageIO
import ReadSnapShareSupport

/// 轻量 Share Extension：贴底半屏；可在扩展内录 m4a。
/// 禁止 OCR / SFSpeechRecognizer / SwiftData（转写在主 App）。
final class ShareViewController: UIViewController {
    private var panelHost: UIHostingController<SharePanelView>?
    private var dimmingView: UIControl?
    private var panelBottomConstraint: NSLayoutConstraint?
    private var payload: PendingPayload = .loading
    private var draft = ""
    private var isBusy = false
    private var thoughtFocusTick = 0
    private let recorder = ExtensionAudioRecorder()

    private enum PendingPayload {
        case loading
        case text(String, host: String?)
        case image(Data, ext: String, thumb: UIImage, host: String?)
        case failed(String)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        setupDimming()
        setupPanel()
        render()
        Task { await loadSharedContent() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let targetHeight = min(max(panelHost?.view.intrinsicContentSize.height ?? 300, 260), view.bounds.height * 0.55)
        let size = CGSize(width: view.bounds.width, height: targetHeight)
        if preferredContentSize != size {
            preferredContentSize = size
        }
    }

    // MARK: - Layout

    private func setupDimming() {
        let dim = UIControl()
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.18)
        dim.addTarget(self, action: #selector(dimmingTapped), for: .touchUpInside)
        dim.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(dim)
        NSLayoutConstraint.activate([
            dim.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            dim.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            dim.topAnchor.constraint(equalTo: view.topAnchor),
            dim.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        dimmingView = dim
    }

    private func setupPanel() {
        let host = UIHostingController(rootView: makePanel())
        host.view.backgroundColor = .clear
        if #available(iOS 16.0, *) {
            host.sizingOptions = [.intrinsicContentSize]
        }
        addChild(host)
        view.addSubview(host.view)
        host.view.translatesAutoresizingMaskIntoConstraints = false

        let bottom = host.view.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
        panelBottomConstraint = bottom

        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottom,
            host.view.heightAnchor.constraint(lessThanOrEqualTo: view.heightAnchor, multiplier: 0.55),
        ])
        host.didMove(toParent: self)
        panelHost = host
    }

    @objc private func dimmingTapped() {
        if recorder.isRecording { return }
        if thoughtFocusTick > 0 {
            thoughtFocusTick = 0
            render()
            view.endEditing(true)
        } else {
            cancel()
        }
    }

    // MARK: - UI

    private func makePanel() -> SharePanelView {
        let preview: SharePanelView.Preview
        switch payload {
        case .loading: preview = .loading
        case .failed(let message): preview = .failed(message)
        case .text(let text, _): preview = .text(text)
        case .image(_, _, let thumb, _): preview = .image(thumb)
        }

        return SharePanelView(
            preview: preview,
            draft: Binding(
                get: { [weak self] in self?.draft ?? "" },
                set: { [weak self] in self?.draft = $0 }
            ),
            isBusy: isBusy,
            requestFocus: thoughtFocusTick > 0,
            recorder: recorder,
            onEditingBegan: { [weak self] in
                self?.thoughtFocusTick = 1
            },
            onSave: { [weak self] in self?.finish() },
            onCancel: { [weak self] in self?.cancel() }
        )
    }

    private func render() {
        panelHost?.rootView = makePanel()
        panelHost?.view.invalidateIntrinsicContentSize()
        view.setNeedsLayout()
    }

    // MARK: - Load

    private func loadSharedContent() async {
        let hostName = guessHostName()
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
                        let thumb = downsample(data: loaded.data, maxPixel: 160)
                            ?? UIImage(systemName: "photo")
                            ?? UIImage()
                        payload = .image(loaded.data, ext: loaded.ext, thumb: thumb, host: hostName)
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
                        payload = .text(text, host: hostName)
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
                    data = image.jpegData(compressionQuality: 0.92)
                } else {
                    data = nil
                }
                continuation.resume(returning: data.map { ($0, ext) })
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

    private func downsample(data: Data, maxPixel: CGFloat) -> UIImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    private func guessHostName() -> String? {
        if let title = (extensionContext?.inputItems.first as? NSExtensionItem)?.attributedTitle?.string,
           !title.isEmpty {
            return title
        }
        return nil
    }

    // MARK: - Save

    private func finish() {
        guard !isBusy else { return }
        view.endEditing(true)
        isBusy = true
        render()

        let audioURL = recorder.prepareFileForSave()
        let split = ShareSmartSplit.split(draft)

        do {
            switch payload {
            case .text(let text, let host):
                _ = try ShareInbox.enqueueText(
                    text,
                    hostAppName: host,
                    title: split.title,
                    userThought: split.thought,
                    audioFileURL: audioURL
                )
            case .image(let data, let ext, _, let host):
                _ = try ShareInbox.enqueueImageData(
                    data,
                    fileExtension: ext,
                    hostAppName: host,
                    title: split.title,
                    userThought: split.thought,
                    audioFileURL: audioURL
                )
            default:
                isBusy = false
                render()
                return
            }
            recorder.reset()
            complete()
        } catch {
            isBusy = false
            payload = .failed("写入共享容器失败：\(error.localizedDescription)")
            render()
        }
    }

    private func cancel() {
        recorder.reset()
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    private func complete() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
