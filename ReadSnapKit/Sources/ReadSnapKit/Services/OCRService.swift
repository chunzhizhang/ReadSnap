import Foundation
import Vision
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
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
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
}
