import UIKit
import SwiftUI
import UniformTypeIdentifiers
import ImageIO
import ReadSnapShareSupport

/// 轻量 Share Extension：全屏透明，仅底部输入卡；点空白处取消。
/// 禁止 OCR / AVAudioRecorder / SFSpeechRecognizer / SwiftData。
final class ShareViewController: UIViewController {
    private var panelHost: UIHostingController<SharePanelView>?
    private var dimmingView: UIControl?
    private var panelBottomConstraint: NSLayoutConstraint?
    private var payload: PendingPayload = .loading
    private var draft = ""
    private var isBusy = false

    private enum PendingPayload {
        case loading
        case text(String, host: String?)
        case image(Data, ext: String, thumb: UIImage, host: String?, suggestedTag: String?)
        case failed(String)
    }

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        // 尽量盖在宿主 App 之上，而不是系统半屏灰底 sheet
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.isOpaque = false
        setupDimming()
        setupPanel()
        render()
        Task { await loadSharedContent() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        clearSystemChrome()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        clearSystemChrome()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        clearSystemChrome()
        // 占满屏：透明区域由我们自己画，系统就不会再垫一层灰底
        let size = UIScreen.main.bounds.size
        if preferredContentSize != size {
            preferredContentSize = size
        }
    }

    // MARK: - Layout

    private func setupDimming() {
        let dim = UIControl()
        // 几乎全透明，仍可点击；底层宿主 App 清晰可见
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.12)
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
        host.view.isOpaque = false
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

    /// 清掉系统分享容器自带的不透明背景，才能透出底层 App
    private func clearSystemChrome() {
        view.backgroundColor = .clear
        view.isOpaque = false
        var node: UIView? = view
        for _ in 0..<6 {
            node = node?.superview
            guard let node else { break }
            node.backgroundColor = .clear
            node.isOpaque = false
        }
        presentationController?.containerView?.backgroundColor = .clear
        presentationController?.containerView?.isOpaque = false
    }

    @objc private func dimmingTapped() {
        // 点输入卡外：立即取消退出
        cancel()
    }

    // MARK: - UI

    private func makePanel() -> SharePanelView {
        let preview: SharePanelView.Preview
        switch payload {
        case .loading: preview = .loading
        case .failed(let message): preview = .failed(message)
        case .text(let text, _): preview = .text(text)
        case .image(_, _, let thumb, _, _): preview = .image(thumb)
        }

        return SharePanelView(
            preview: preview,
            displayTags: inferredDisplayTags(),
            draft: Binding(
                get: { [weak self] in self?.draft ?? "" },
                set: { [weak self] in self?.draft = $0 }
            ),
            isBusy: isBusy,
            requestFocus: false,
            onEditingBegan: {},
            onSave: { [weak self] in self?.finish() },
            onCancel: { [weak self] in self?.cancel() }
        )
    }

    /// `#suggestedName`（优先）/ `#《书名》` + `# 来自 宿主` + `#截图`；无 suggestedName 时退回来源 chip
    private func inferredDisplayTags() -> [String] {
        switch payload {
        case .text(let text, let host):
            let book = ShareTagInference.guessBookTitle(from: text)
            let source = ShareTagInference.resolveSourceName(hostAppName: host, isImage: false)
            return ShareTagInference.displayChipLabels(
                bookTitle: book,
                sourceName: source,
                isImage: false
            )
        case .image(_, _, _, let host, let suggestedTag):
            let source = ShareTagInference.resolveSourceName(hostAppName: host, isImage: true)
            // suggestedName 优先；没有时才用「来自 Safari」等来源 chip 兜底
            if let suggestedTag, !suggestedTag.isEmpty {
                return ShareTagInference.displayChipLabels(
                    bookTitle: suggestedTag,
                    sourceName: "截图",
                    isImage: true
                )
            }
            return ShareTagInference.displayChipLabels(
                bookTitle: nil,
                sourceName: source,
                isImage: true
            )
        default:
            return []
        }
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
            payload = .failed(String(localized: "没有可保存的内容"))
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
                        let suggestedTag = ShareTagInference.tagFromSuggestedName(
                            suggestedName(for: provider, item: item)
                        )
                        payload = .image(
                            loaded.data,
                            ext: loaded.ext,
                            thumb: thumb,
                            host: hostName,
                            suggestedTag: suggestedTag
                        )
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

        payload = .failed(String(localized: "暂不支持该类型的分享内容"))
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

    /// 优先 `NSItemProvider.suggestedName`；部分宿主会把标题放在 extension item 上
    private func suggestedName(for provider: NSItemProvider, item: NSExtensionItem) -> String? {
        if let name = provider.suggestedName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !name.isEmpty {
            return name
        }
        if let content = item.attributedContentText?.string
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !content.isEmpty {
            // 长正文不当文件名；只取首行短标题
            let first = content.split(whereSeparator: \.isNewline).first.map(String.init) ?? content
            if first.count <= 80 { return first }
        }
        return nil
    }

    // MARK: - Save

    private func finish() {
        guard !isBusy else { return }
        view.endEditing(true)
        isBusy = true
        render()

        // v7.0：整框选填说明 = title；不收想法
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleOrNil = title.isEmpty ? nil : title

        // 免费版条数早拦：避免入队后主 App 再弹墙才发现存不进
        if !LicenseGate.canCreateNote() {
            isBusy = false
            payload = .failed(String(localized: "license.share.limit \(LicenseGate.freeNoteLimit)"))
            render()
            return
        }

        do {
            switch payload {
            case .text(let text, let host):
                _ = try ShareInbox.enqueueText(
                    text,
                    hostAppName: host,
                    title: titleOrNil,
                    userThought: nil
                )
            case .image(let data, let ext, _, let host, let suggestedTag):
                _ = try ShareInbox.enqueueImageData(
                    data,
                    fileExtension: ext,
                    hostAppName: host,
                    title: titleOrNil,
                    userThought: nil,
                    suggestedTag: suggestedTag
                )
            default:
                isBusy = false
                render()
                return
            }
            complete()
        } catch {
            isBusy = false
            payload = .failed(String(localized: "写入共享容器失败：\(error.localizedDescription)"))
            render()
        }
    }

    private func cancel() {
        view.endEditing(true)
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    private func complete() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
