//
//  NoteImageViewer.swift
//  ReadSnap — §10.6 全屏图片查看器：宽度铺满 + 缩放 + Live Text 选字 + 动作菜单
//

import SwiftUI
import Photos
import VisionKit
import ReadSnapKit

struct NoteImageViewer: View {
    let images: [UIImage]
    var initialIndex: Int = 0
    /// 提取文字后写回笔记 OCR / 原文（不新建笔记）
    var onExtractedText: ((String) -> Void)?
    var onClose: () -> Void

    @State private var index: Int = 0
    @State private var showMenu = false
    @State private var showChrome = true
    @State private var isExtracting = false
    @State private var toast: String?
    @State private var shareURL: URL?

    var body: some View {
        ZStack {
            Color(hex: 0x0B0A08).ignoresSafeArea()

            TabView(selection: $index) {
                ForEach(Array(images.enumerated()), id: \.offset) { i, image in
                    ZoomableLiveTextImage(image: image, onSingleTap: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showChrome.toggle()
                        }
                    })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: images.count > 1 ? .automatic : .never))
            .ignoresSafeArea()

            if showChrome {
                VStack(spacing: 0) {
                    topBar
                    Spacer()
                    if images.count > 1 {
                        Text(String(localized: "viewer.page \(index + 1) \(images.count)"))
                            .font(AppTheme.sans(11))
                            .foregroundStyle(Color(hex: 0x6E6A60))
                            .padding(.bottom, 8)
                    }
                    Text("viewer.hint")
                        .font(AppTheme.sans(11))
                        .foregroundStyle(Color(hex: 0x6E6A60))
                        .padding(.bottom, 28)
                }
            }

            if showMenu {
                menuOverlay
            }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(AppTheme.sans(13))
                    .foregroundStyle(AppTheme.cream)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.78))
                    .clipShape(Capsule())
                    .padding(.bottom, 40)
                    .transition(.opacity)
            }
        }
        .sheet(item: Binding(
            get: { shareURL.map { SharePayload(url: $0) } },
            set: { shareURL = $0?.url }
        )) { item in
            ActivityView(items: [item.url])
        }
        .onAppear {
            index = min(max(0, initialIndex), max(0, images.count - 1))
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(!showChrome)
    }

    // MARK: - Top

    private var topBar: some View {
        HStack(spacing: 12) {
            Button(action: onClose) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                    Text("viewer.back")
                        .font(AppTheme.sans(15))
                }
                .foregroundStyle(Color(hex: 0xE8E2D2))
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                showMenu = true
            } label: {
                Text("···")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color(hex: 0xE8E2D2))
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.55), Color.black.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        )
    }

    // MARK: - Menu

    private var menuOverlay: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { showMenu = false }

            VStack(spacing: 8) {
                menuItem(
                    title: String(localized: "viewer.saveAlbum"),
                    subtitle: String(localized: "viewer.saveAlbum.sub")
                ) {
                    showMenu = false
                    Task { await saveToAlbum() }
                }
                menuItem(
                    title: String(localized: "viewer.share"),
                    subtitle: nil
                ) {
                    showMenu = false
                    Task { await prepareShare() }
                }
                menuItem(
                    title: String(localized: "viewer.extract"),
                    subtitle: String(localized: "viewer.extract.sub")
                ) {
                    showMenu = false
                    Task { await extractText() }
                }

                Button {
                    showMenu = false
                } label: {
                    Text("viewer.cancel")
                        .font(AppTheme.sans(15, weight: .medium))
                        .foregroundStyle(AppTheme.premiumGold)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Color(hex: 0x1C1B18).opacity(0.96))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 20)
        }
    }

    private func menuItem(title: String, subtitle: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                HStack {
                    if isExtracting, title == String(localized: "viewer.extract") {
                        ProgressView().tint(Color(hex: 0xE8E2D2))
                    }
                    Text(title)
                        .font(AppTheme.sans(15))
                        .foregroundStyle(Color(hex: 0xE8E2D2))
                }
                if let subtitle {
                    Text(subtitle)
                        .font(AppTheme.sans(11))
                        .foregroundStyle(Color(hex: 0x8C887D))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(Color(hex: 0x1C1B18).opacity(0.96))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isExtracting)
    }

    // MARK: - Actions

    private var currentImage: UIImage? {
        guard images.indices.contains(index) else { return nil }
        return images[index]
    }

    private func saveToAlbum() async {
        guard let image = currentImage else { return }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            flash(String(localized: "stitch.toast.photoDenied"))
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
            flash(String(localized: "stitch.toast.saved"))
        } catch {
            flash(error.localizedDescription)
        }
    }

    private func prepareShare() async {
        guard let image = currentImage, let data = image.pngData() else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ReadSnap-Share-\(UUID().uuidString).png")
        do {
            try data.write(to: url)
            shareURL = url
        } catch {
            flash(error.localizedDescription)
        }
    }

    private func extractText() async {
        guard let image = currentImage else { return }
        isExtracting = true
        defer { isExtracting = false }
        do {
            let text = try await OCRService.recognize(image: image)
            onExtractedText?(text)
            flash(String(localized: "viewer.extract.done \(text.count)"))
            try? await Task.sleep(nanoseconds: 550_000_000)
            onClose()
        } catch {
            flash(String(localized: "stitch.toast.ocrFail"))
        }
    }

    private func flash(_ message: String) {
        withAnimation { toast = message }
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            await MainActor.run { withAnimation { toast = nil } }
        }
    }
}

// MARK: - Zoom + Live Text

/// UIScrollView 缩放 + VisionKit Live Text 选字（长按选中、调范围、复制）
private struct ZoomableLiveTextImage: UIViewRepresentable {
    let image: UIImage
    var onSingleTap: (() -> Void)?

    func makeUIView(context: Context) -> ZoomableLiveTextScrollView {
        let view = ZoomableLiveTextScrollView()
        view.onSingleTap = onSingleTap
        view.setImage(image)
        return view
    }

    func updateUIView(_ uiView: ZoomableLiveTextScrollView, context: Context) {
        uiView.onSingleTap = onSingleTap
        if uiView.currentImage?.cgImage !== image.cgImage {
            uiView.setImage(image)
        }
    }
}

private final class ZoomableLiveTextScrollView: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let interaction = ImageAnalysisInteraction()
    private let analyzer = ImageAnalyzer()
    private var analyzeTask: Task<Void, Never>?
    /// 宽度铺满时的 zoomScale
    private var fittedZoom: CGFloat = 1
    /// makeUIView 时 bounds 常为 0，等首次有效 layout 再强制宽度铺满
    private var pendingFitToWidth = false
    private var lastLayoutSize: CGSize = .zero
    var currentImage: UIImage?
    var onSingleTap: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        scrollView.delegate = self
        scrollView.showsVerticalScrollIndicator = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.bouncesZoom = true
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.backgroundColor = .clear
        addSubview(scrollView)

        // 用 top-left 对齐 + 手动缩放，避免 aspectFit 再套一层缩放导致宽度对不齐
        imageView.contentMode = .topLeft
        imageView.isUserInteractionEnabled = true
        imageView.backgroundColor = .clear
        scrollView.addSubview(imageView)

        // Live Text：长按选字、拖动手柄调范围、系统菜单复制
        interaction.preferredInteractionTypes = [.textSelection]
        imageView.addInteraction(interaction)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)

        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap))
        singleTap.numberOfTapsRequired = 1
        singleTap.require(toFail: doubleTap)
        singleTap.delegate = self
        scrollView.addGestureRecognizer(singleTap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = bounds
        let sizeChanged = abs(bounds.width - lastLayoutSize.width) > 0.5
            || abs(bounds.height - lastLayoutSize.height) > 0.5
        lastLayoutSize = bounds.size

        // 首次有有效尺寸，或转屏后：强制宽度铺满
        if pendingFitToWidth || sizeChanged {
            updateZoomScales(forceFitWidth: true)
            pendingFitToWidth = bounds.width <= 1
        } else {
            updateZoomScales(forceFitWidth: false)
        }
    }

    func setImage(_ image: UIImage) {
        currentImage = image
        imageView.image = image
        // 使用点尺寸；scale 已体现在 size 中
        let pointSize = image.size
        imageView.transform = .identity
        imageView.frame = CGRect(origin: .zero, size: pointSize)
        scrollView.zoomScale = 1
        scrollView.contentSize = pointSize
        interaction.analysis = nil
        pendingFitToWidth = true
        setNeedsLayout()
        // bounds 已就绪时立刻铺满；否则等 layoutSubviews
        if bounds.width > 1 {
            layoutIfNeeded()
        }
        analyzeTask?.cancel()
        analyzeTask = Task { [weak self] in
            await self?.analyze(image)
        }
    }

    private func analyze(_ image: UIImage) async {
        let config = ImageAnalyzer.Configuration([.text])
        do {
            let analysis = try await analyzer.analyze(image, configuration: config)
            await MainActor.run {
                guard !Task.isCancelled else { return }
                guard self.currentImage?.size == image.size,
                      self.currentImage?.cgImage === image.cgImage || self.currentImage === image
                else { return }
                self.interaction.analysis = analysis
            }
        } catch {
            // Live Text 不可用时仍可缩放浏览
        }
    }

    private func updateZoomScales(forceFitWidth: Bool) {
        guard let image = currentImage, bounds.width > 1, bounds.height > 1 else { return }
        let imageSize = image.size
        guard imageSize.width > 1, imageSize.height > 1 else { return }

        // 默认：宽度 = 屏宽（长图纵向滑动）
        let widthScale = bounds.width / imageSize.width
        fittedZoom = widthScale

        // 允许缩小一点看全貌，放大到约 3× 铺满宽或接近 1:1 像素
        let minScale = min(widthScale, bounds.height / imageSize.height)
        scrollView.minimumZoomScale = max(0.05, min(minScale, widthScale))
        let pixelScale = (imageSize.width * image.scale) / (bounds.width * UIScreen.main.scale)
        scrollView.maximumZoomScale = max(widthScale * 3, widthScale * max(pixelScale, 1), widthScale + 0.01)

        if forceFitWidth {
            scrollView.zoomScale = fittedZoom
            pendingFitToWidth = false
        } else {
            // 夹在合法范围内，避免布局抖动把缩放打飞
            let z = min(max(scrollView.zoomScale, scrollView.minimumZoomScale), scrollView.maximumZoomScale)
            if abs(z - scrollView.zoomScale) > 0.001 {
                scrollView.zoomScale = z
            }
        }
        centerContent()
    }

    private func centerContent() {
        let boundsSize = scrollView.bounds.size
        let contentSize = scrollView.contentSize
        // 宽度已铺满时 x=0；高度不足一屏时垂直居中
        let offsetX = contentSize.width < boundsSize.width
            ? (boundsSize.width - contentSize.width) * 0.5
            : 0
        let offsetY = contentSize.height < boundsSize.height
            ? (boundsSize.height - contentSize.height) * 0.5
            : 0
        scrollView.contentInset = UIEdgeInsets(top: offsetY, left: offsetX, bottom: offsetY, right: offsetX)
    }

    // MARK: Gestures

    @objc private func handleSingleTap() {
        onSingleTap?()
    }

    @objc private func handleDoubleTap(_ gr: UITapGestureRecognizer) {
        if scrollView.zoomScale > fittedZoom * 1.05 {
            scrollView.setZoomScale(fittedZoom, animated: true)
        } else {
            let point = gr.location(in: imageView)
            let target = min(scrollView.maximumZoomScale, fittedZoom * 2.2)
            let size = scrollView.bounds.size
            let w = size.width / target
            let h = size.height / target
            let rect = CGRect(x: point.x - w / 2, y: point.y - h / 2, width: w, height: h)
            scrollView.zoom(to: rect, animated: true)
        }
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }

    // MARK: UIScrollViewDelegate

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerContent()
    }
}

// MARK: - Share helpers

private struct SharePayload: Identifiable {
    let url: URL
    var id: String { url.path }
}

private struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
