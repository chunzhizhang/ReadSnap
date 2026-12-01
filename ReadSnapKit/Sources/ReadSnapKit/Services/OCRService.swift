import Foundation
@preconcurrency import Vision
import UIKit
import CoreImage

public enum OCRService {
    public enum OCRError: Error {
        case invalidImage
        case emptyResult
    }

    /// 本地 OCR，支持中文，不上传。
    /// 长图会分块识别再拼接，避免整图被压得过小导致大量错字。
    public static func recognize(image: UIImage) async throws -> String {
        guard let prepared = prepareImage(image) else { throw OCRError.invalidImage }

        let tiles = makeTiles(prepared)
        var allLines: [String] = []

        for tile in tiles {
            let lines = try await recognizeTile(tile)
            allLines = mergeLines(allLines, next: lines)
        }

        let text = allLines.joined(separator: "\n").cleanOCRText()
        if text.isEmpty { throw OCRError.emptyResult }
        return text
    }

    // MARK: - Preprocess

    /// 放大过窄长图 + 轻度对比增强，提升汉字笔画可读性
    private static func prepareImage(_ image: UIImage) -> CGImage? {
        guard var cg = image.cgImage ?? image.normalizedForOCR()?.cgImage else { return nil }

        let minWidth = 1200
        if cg.width < minWidth {
            let scale = CGFloat(minWidth) / CGFloat(cg.width)
            let newW = minWidth
            let newH = max(1, Int(CGFloat(cg.height) * scale))
            if let ctx = CGContext(
                data: nil,
                width: newW,
                height: newH,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) {
                ctx.interpolationQuality = .high
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: newW, height: newH))
                if let up = ctx.makeImage() { cg = up }
            }
        }

        // 对比度 / 锐化（失败则退回原图）
        if let enhanced = enhanceContrast(cg) {
            return enhanced
        }
        return cg
    }

    private static func enhanceContrast(_ image: CGImage) -> CGImage? {
        var current = CIImage(cgImage: image)
        if let contrast = CIFilter(name: "CIColorControls") {
            contrast.setValue(current, forKey: kCIInputImageKey)
            contrast.setValue(1.12, forKey: kCIInputContrastKey)
            contrast.setValue(0.0, forKey: kCIInputBrightnessKey)
            contrast.setValue(0.0, forKey: kCIInputSaturationKey)
            if let out = contrast.outputImage { current = out }
        }
        if let sharp = CIFilter(name: "CIUnsharpMask") {
            sharp.setValue(current, forKey: kCIInputImageKey)
            sharp.setValue(1.2, forKey: kCIInputRadiusKey)
            sharp.setValue(0.45, forKey: kCIInputIntensityKey)
            if let out = sharp.outputImage { current = out }
        }
        let context = CIContext(options: [.useSoftwareRenderer: false])
        return context.createCGImage(current, from: current.extent)
    }

    // MARK: - Tiling

    /// 超高长图按「约 2 屏」切块，重叠 12%，减轻 Vision 对整图缩放导致的错识
    private static func makeTiles(_ image: CGImage) -> [CGImage] {
        let w = image.width
        let h = image.height
        let aspect = CGFloat(h) / CGFloat(max(w, 1))
        // 普通截图不分块
        guard aspect > 2.2, h > 2200 else { return [image] }

        let tileH = min(h, max(1600, Int(CGFloat(w) * 2.1)))
        let overlap = max(120, tileH / 8)
        var tiles: [CGImage] = []
        var y = 0
        while y < h {
            let height = min(tileH, h - y)
            if let tile = image.cropping(to: CGRect(x: 0, y: y, width: w, height: height)) {
                tiles.append(tile)
            }
            if y + height >= h { break }
            y += max(1, tileH - overlap)
        }
        return tiles.isEmpty ? [image] : tiles
    }

    // MARK: - Single tile OCR

    private static func recognizeTile(_ cgImage: CGImage) async throws -> [String] {
        try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                let lines = Self.bodyLines(from: observations)
                continuation.resume(returning: lines)
            }
            request.recognitionLevel = .accurate
            // 中文长图上语言校正常把生僻/引文「改错」；关闭更稳
            request.usesLanguageCorrection = false
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            request.minimumTextHeight = 0.012
            if #available(iOS 16.0, *) {
                request.automaticallyDetectsLanguage = true
            }
            // 优先新引擎
            request.revision = VNRecognizeTextRequestRevision3

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// 过滤网文阅读器段末想法气泡：字号明显小于正文、或单独识别成数字/易混字。
    /// 按阅读顺序（上→下，同行左→右）输出。
    private static func bodyLines(from observations: [VNRecognizedTextObservation]) -> [String] {
        guard !observations.isEmpty else { return [] }

        let heights = observations.map(\.boundingBox.height).sorted()
        let medianHeight = heights[heights.count / 2]
        let smallThreshold = max(medianHeight * 0.55, 0.012)

        struct Item {
            let text: String
            let box: CGRect
            let confidence: Float
        }

        var items: [Item] = []
        for obs in observations {
            // 取置信度最高候选；过低则尝试次选
            let candidates = obs.topCandidates(3)
            guard let best = candidates.first else { continue }
            let picked: VNRecognizedText
            if best.confidence >= 0.35 {
                picked = best
            } else if let second = candidates.dropFirst().first, second.confidence > best.confidence {
                picked = second
            } else {
                picked = best
            }

            let text = picked.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            let box = obs.boundingBox
            let isSmall = box.height < smallThreshold
            let isRightSide = box.midX > 0.72
            let looksLikeBubbleToken = isBubbleToken(text)

            if isSmall && (isRightSide || looksLikeBubbleToken) { continue }
            if looksLikeBubbleToken && text.count <= 2 && box.height < medianHeight * 0.75 {
                continue
            }
            // 置信度极低的短串多半是噪点
            if picked.confidence < 0.25 && text.count <= 2 { continue }

            items.append(Item(text: text, box: box, confidence: picked.confidence))
        }

        // Vision 坐标系原点在左下：按 top 降序，同行按 x 升序
        items.sort { a, b in
            let ay = a.box.midY
            let by = b.box.midY
            if abs(ay - by) > max(medianHeight * 0.45, 0.008) {
                return ay > by
            }
            return a.box.minX < b.box.minX
        }

        return items.map(\.text)
    }

    /// 分块结果去重合并：后一块开头若与前一块结尾高度相似则跳过
    private static func mergeLines(_ previous: [String], next: [String]) -> [String] {
        guard !previous.isEmpty else { return next }
        guard !next.isEmpty else { return previous }

        let tail = previous.suffix(8).map(normalizeForCompare)
        var start = 0
        let maxLook = min(8, next.count)
        for i in 1...maxLook {
            let head = next.prefix(i).map(normalizeForCompare)
            if Array(tail.suffix(i)) == Array(head) {
                start = i
            }
        }
        // 模糊：单行包含关系也去重
        if start == 0, let last = previous.last, let first = next.first {
            let a = normalizeForCompare(last)
            let b = normalizeForCompare(first)
            if !a.isEmpty, !b.isEmpty, (a.contains(b) || b.contains(a)), abs(a.count - b.count) <= 6 {
                start = 1
            }
        }
        return previous + Array(next.dropFirst(start))
    }

    private static func normalizeForCompare(_ s: String) -> String {
        s.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "　", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 气泡计数本身，或 Vision 常把 1/11/14 误读成的短 token
    private static func isBubbleToken(_ text: String) -> Bool {
        if text.range(of: #"^\d{1,3}$"#, options: .regularExpression) != nil {
            return true
        }
        let confusables: Set<Character> = ["回", "同", "口", "曰", "D", "d", "O", "〇"]
        return text.count <= 2 && text.allSatisfy { confusables.contains($0) }
    }
}

private extension UIImage {
    func normalizedForOCR() -> UIImage? {
        if imageOrientation == .up { return self }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
