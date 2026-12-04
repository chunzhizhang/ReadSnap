import Accelerate
import AVFoundation
import CoreGraphics
import Foundation

/// 录屏 → 有序去重帧（偏少、偏快：匹配在引擎里做）
public enum VideoFrameExtractor {
    public struct Options: Sendable {
        public var sampleInterval: Double
        public var dedupThreshold: Float
        public var maxWidth: Int
        public var minFrames: Int
        public var maxFrames: Int

        /// 最终长图要直接喂 OCR：宽边过低时中文错识率会陡升（匹配分辨率另算）。
        /// 稳定性基线：抽帧参数钉死，禁止随单点 bug 再拧。目标 <10s。
        public static let `default` = Options(
            sampleInterval: 0.24,
            dedupThreshold: 0.024,
            maxWidth: 1080,
            minFrames: 2,
            maxFrames: 40
        )

        public init(
            sampleInterval: Double,
            dedupThreshold: Float,
            maxWidth: Int,
            minFrames: Int,
            maxFrames: Int
        ) {
            self.sampleInterval = sampleInterval
            self.dedupThreshold = dedupThreshold
            self.maxWidth = maxWidth
            self.minFrames = minFrames
            self.maxFrames = maxFrames
        }
    }

    public static func frames(
        from url: URL,
        options: Options = .default,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> [CGImage] {
        let asset = AVURLAsset(url: url)
        let durationTime = try await asset.load(.duration)
        let duration = CMTimeGetSeconds(durationTime)
        guard duration.isFinite, duration > 0.05 else { throw StitchError.tooFewImages }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: options.maxWidth, height: options.maxWidth * 3)
        let tol = CMTime(seconds: min(0.12, options.sampleInterval * 0.45), preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tol
        generator.requestedTimeToleranceAfter = tol

        // 目标帧数封顶，按时长自适应间隔
        let idealCount = min(options.maxFrames, max(options.minFrames, Int(duration / options.sampleInterval) + 1))
        let step = max(options.sampleInterval, duration / Double(max(idealCount - 1, 1)))

        var times: [Double] = []
        var t = 0.0
        while t < duration - 0.01 {
            times.append(t)
            t += step
        }
        let tail = max(0, duration - 0.02)
        if times.last.map({ abs($0 - tail) > step * 0.35 }) ?? true {
            times.append(tail)
        }

        var raw: [(image: CGImage, fp: [Float])] = []
        raw.reserveCapacity(times.count)

        for (idx, sec) in times.enumerated() {
            let cm = CMTime(seconds: sec, preferredTimescale: 600)
            var actual = CMTime.zero
            if let cg = try? generator.copyCGImage(at: cm, actualTime: &actual),
               let fp = fingerprint(cg) {
                raw.append((cg, fp))
            }
            progress?(min(0.92, Double(idx + 1) / Double(max(times.count, 1)) * 0.92))
        }

        guard raw.count >= 2 else { throw StitchError.tooFewImages }

        var kept: [CGImage] = [raw[0].image]
        var lastFp = raw[0].fp
        for i in 1..<raw.count {
            if meanAbsDiff(lastFp, raw[i].fp) >= options.dedupThreshold {
                kept.append(raw[i].image)
                lastFp = raw[i].fp
            }
        }

        if kept.count < options.minFrames {
            kept = []
            let strideN = max(1, raw.count / max(options.minFrames, 2))
            for i in stride(from: 0, to: raw.count, by: strideN) {
                kept.append(raw[i].image)
            }
            kept.append(raw[raw.count - 1].image)
        }

        if kept.count > options.maxFrames {
            let strideN = max(1, kept.count / options.maxFrames)
            var reduced: [CGImage] = []
            for i in stride(from: 0, to: kept.count, by: strideN) {
                reduced.append(kept[i])
            }
            if (kept.count - 1) % strideN != 0 {
                reduced.append(kept[kept.count - 1])
            }
            kept = reduced
        }

        progress?(1.0)
        guard kept.count >= options.minFrames else { throw StitchError.tooFewImages }
        return kept
    }

    private static func fingerprint(_ image: CGImage) -> [Float]? {
        let w = 32
        let h = max(1, Int(CGFloat(image.height) * CGFloat(w) / CGFloat(image.width)))
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return nil }
        let count = w * h
        let ptr = data.bindMemory(to: UInt8.self, capacity: count)
        var out = [Float](repeating: 0, count: count)
        out.withUnsafeMutableBufferPointer { buf in
            vDSP_vfltu8(ptr, 1, buf.baseAddress!, 1, vDSP_Length(count))
        }
        var scale: Float = 1.0 / 255.0
        out.withUnsafeMutableBufferPointer { buf in
            vDSP_vsmul(buf.baseAddress!, 1, &scale, buf.baseAddress!, 1, vDSP_Length(count))
        }
        return out
    }

    private static func meanAbsDiff(_ a: [Float], _ b: [Float]) -> Float {
        let n = min(a.count, b.count)
        guard n > 0 else { return 1 }
        var sum: Float = 0
        for i in 0..<n { sum += abs(a[i] - b[i]) }
        return sum / Float(n)
    }
}
