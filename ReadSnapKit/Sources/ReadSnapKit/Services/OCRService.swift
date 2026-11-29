import Foundation
@preconcurrency import Vision
import UIKit

public enum OCRService {
    public enum OCRError: Error {
        case invalidImage
        case emptyResult
    }

    /// 本地 OCR，支持中文，不上传
    public static func recognize(image: UIImage) async throws -> String {
        guard let cgImage = image.cgImage else { throw OCRError.invalidImage }

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                // 先丢掉段末「想法气泡」一类矮小/偏右的块，再拼行清洗
                let lines = Self.bodyLines(from: observations)
                // Vision 纯文本 → cleanOCRText → 供写入 Note.sourceText
                let text = lines.joined(separator: "\n").cleanOCRText()
                if text.isEmpty {
                    continuation.resume(throwing: OCRError.emptyResult)
                } else {
                    continuation.resume(returning: text)
                }
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]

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
    private static func bodyLines(from observations: [VNRecognizedTextObservation]) -> [String] {
        guard !observations.isEmpty else { return [] }

        let heights = observations.map(\.boundingBox.height).sorted()
        let medianHeight = heights[heights.count / 2]
        let smallThreshold = max(medianHeight * 0.55, 0.012)

        return observations.compactMap { obs in
            guard let raw = obs.topCandidates(1).first?.string else { return nil }
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }

            let box = obs.boundingBox
            let isSmall = box.height < smallThreshold
            let isRightSide = box.midX > 0.72
            let looksLikeBubbleToken = isBubbleToken(text)

            // 矮且偏右，或矮且本身就是气泡数字/误读字 → 丢掉
            if isSmall && (isRightSide || looksLikeBubbleToken) {
                return nil
            }
            if looksLikeBubbleToken && text.count <= 2 && box.height < medianHeight * 0.75 {
                return nil
            }
            return text
        }
    }

    /// 气泡计数本身，或 Vision 常把 1/11/14 误读成的短 token
    private static func isBubbleToken(_ text: String) -> Bool {
        if text.range(of: #"^\d{1,3}$"#, options: .regularExpression) != nil {
            return true
        }
        // 1→回/D，11→回，14→同；偶发口/曰/〇
        let confusables: Set<Character> = ["回", "同", "口", "曰", "D", "d", "O", "〇"]
        return text.count <= 2 && text.allSatisfy { confusables.contains($0) }
    }
}
