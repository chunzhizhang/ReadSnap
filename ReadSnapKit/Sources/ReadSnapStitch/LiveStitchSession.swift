import CoreGraphics
import Foundation
import QuartzCore

/// Broadcast 扩展用的流式拼接会话（低内存：只保留画布 + 上一帧）
///
/// 用法：密来的视频帧先 `shouldKeep` 去重/降频，再 `ingest`；结束时 `finish()`。
public final class LiveStitchSession: @unchecked Sendable {
    public struct Options: Sendable {
        public var maxWidth: Int
        public var topCropRatio: CGFloat
        public var bottomCropRatio: CGFloat
        public var dedupThreshold: Float
        public var minInterval: CFTimeInterval
        public var maxScrollHeight: Int

        /// 输出宽过窄时汉字笔画糊掉，OCR 会大量错字；匹配仍用缩略灰度，不必跟着降输出宽。
        public static let `default` = Options(
            maxWidth: 720,
            topCropRatio: 0.08,
            bottomCropRatio: 0.06,
            dedupThreshold: 0.016,
            minInterval: 0.22,
            maxScrollHeight: 16_000
        )

        public init(
            maxWidth: Int,
            topCropRatio: CGFloat,
            bottomCropRatio: CGFloat,
            dedupThreshold: Float,
            minInterval: CFTimeInterval,
            maxScrollHeight: Int
        ) {
            self.maxWidth = maxWidth
            self.topCropRatio = topCropRatio
            self.bottomCropRatio = bottomCropRatio
            self.dedupThreshold = dedupThreshold
            self.minInterval = minInterval
            self.maxScrollHeight = maxScrollHeight
        }
    }

    private let options: Options
    private var chromeTop = 0
    private var chromeBottom = 0
    private var chromeLocked = false

    private var scrollCanvas: CGImage?
    private var firstFrame: CGImage?
    private var lastFrame: CGImage?
    private var lastFp: [Float]?
    private var lastAcceptedAt: CFTimeInterval = 0
    private var ingestedCount = 0
    private var bootstrap: [CGImage] = []

    public init(options: Options = .default) {
        self.options = options
    }

    public var frameCount: Int { ingestedCount }

    /// 是否值得送进拼接（降频 + 去重）
    public func shouldKeep(_ image: CGImage, now: CFTimeInterval = CACurrentMediaTime()) -> Bool {
        if now - lastAcceptedAt < options.minInterval { return false }
        guard let scaled = downscale(image, maxWidth: options.maxWidth),
              let fp = fingerprint(scaled) else { return false }
        if let lastFp, meanAbsDiff(lastFp, fp) < options.dedupThreshold {
            return false
        }
        return true
    }

    public func ingest(_ image: CGImage, now: CFTimeInterval = CACurrentMediaTime()) {
        guard let scaled = downscale(image, maxWidth: options.maxWidth),
              let fp = fingerprint(scaled) else { return }
        if let lastFp, meanAbsDiff(lastFp, fp) < options.dedupThreshold { return }
        lastAcceptedAt = now
        lastFp = fp
        ingestedCount += 1

        if !chromeLocked {
            bootstrap.append(scaled)
            if bootstrap.count >= 3 {
                lockChrome(from: bootstrap)
                // 用引导帧启动画布
                for frame in bootstrap {
                    appendFrame(frame)
                }
                bootstrap.removeAll(keepingCapacity: false)
            }
            return
        }

        appendFrame(scaled)
    }

    public func finish() throws -> CGImage {
        if !chromeLocked, bootstrap.count >= 2 {
            lockChrome(from: bootstrap)
            for frame in bootstrap { appendFrame(frame) }
            bootstrap.removeAll(keepingCapacity: false)
        }

        guard var canvas = scrollCanvas,
              let first = firstFrame,
              let last = lastFrame
        else {
            throw StitchError.tooFewImages
        }

        guard let topBar = crop(first, x: 0, y: 0, width: first.width, height: max(1, chromeTop)),
              let bottomBar = crop(
                last,
                x: 0,
                y: last.height - max(1, chromeBottom),
                width: last.width,
                height: max(1, chromeBottom)
              )
        else {
            return canvas
        }

        canvas = try stackNoOverlap(top: topBar, bottom: canvas)
        canvas = try stackNoOverlap(top: canvas, bottom: bottomBar)
        return canvas
    }

    // MARK: - Private

    private func lockChrome(from frames: [CGImage]) {
        let h = frames[0].height
        // 简化：固定比例；流式场景跨帧差分不稳定时用回退更稳
        chromeTop = max(1, Int(CGFloat(h) * options.topCropRatio))
        chromeBottom = max(1, Int(CGFloat(h) * options.bottomCropRatio))
        // 若帧间顶底几乎不变，可略收紧
        if frames.count >= 2,
           let a = gray(frames[0]), let b = gray(frames[frames.count / 2]) {
            let refined = refineChrome(a: a, b: b, fallbackTop: chromeTop, fallbackBottom: chromeBottom)
            chromeTop = refined.top
            chromeBottom = refined.bottom
        }
        chromeLocked = true
    }

    private func refineChrome(a: GrayImage, b: GrayImage, fallbackTop: Int, fallbackBottom: Int) -> (top: Int, bottom: Int) {
        let h = min(a.height, b.height)
        let w = min(a.width, b.width)
        var top = 0
        while top < h / 4 {
            var sum: Float = 0
            let ba = top * a.width
            let bb = top * b.width
            for x in stride(from: 0, to: w, by: 2) {
                sum += abs(a.pixels[ba + x] - b.pixels[bb + x])
            }
            if sum / Float(max(w / 2, 1)) > 0.02 { break }
            top += 1
        }
        var bottom = 0
        while bottom < h / 4 {
            let ya = h - 1 - bottom
            let yb = h - 1 - bottom
            var sum: Float = 0
            let ba = ya * a.width
            let bb = yb * b.width
            for x in stride(from: 0, to: w, by: 2) {
                sum += abs(a.pixels[ba + x] - b.pixels[bb + x])
            }
            if sum / Float(max(w / 2, 1)) > 0.02 { break }
            bottom += 1
        }
        let scaleY = CGFloat(fallbackTop + fallbackBottom > 0 ? 1 : 1)
        _ = scaleY
        // a/b 与帧同尺寸
        let t = top < 8 ? fallbackTop : top
        let bt = bottom < 8 ? fallbackBottom : bottom
        if t + bt > h / 2 { return (fallbackTop, fallbackBottom) }
        return (t, bt)
    }

    private func appendFrame(_ frame: CGImage) {
        let scrollH = frame.height - chromeTop - chromeBottom
        guard scrollH > 32 else { return }

        guard let previous = lastFrame, scrollCanvas != nil else {
            if firstFrame == nil { firstFrame = frame }
            if let body = crop(frame, x: 0, y: chromeTop, width: frame.width, height: scrollH) {
                scrollCanvas = body
            }
            lastFrame = frame
            return
        }

        defer { lastFrame = frame }

        guard let canvas = scrollCanvas else { return }
        if canvas.height >= options.maxScrollHeight { return }

        let dy = estimateDy(previous: previous, next: frame)
        guard let dy, dy > 2 else { return }

        let take = min(dy, scrollH)
        let blend = min(5, max(2, take / 80))
        let sliceH = min(take + blend, scrollH)
        let sliceY = frame.height - chromeBottom - sliceH
        guard let slice = crop(frame, x: 0, y: sliceY, width: frame.width, height: sliceH) else { return }
        if let merged = try? stackWithDarkBlend(top: canvas, bottom: slice, blend: min(blend, sliceH - 1)) {
            scrollCanvas = merged
        }
    }

    private func estimateDy(previous: CGImage, next: CGImage) -> Int? {
        guard let pg = gray(previous), let ng = gray(next) else { return nil }
        let h = min(pg.height, ng.height)
        let top = Int(CGFloat(h) * CGFloat(chromeTop) / CGFloat(previous.height))
        let bot = Int(CGFloat(h) * CGFloat(chromeBottom) / CGFloat(previous.height))
        let scroll = h - top - bot
        guard scroll > 40 else { return nil }

        // 底带 SAD + 最小可靠位移，避免密文中部锚点把 dy 估大造成重复
        let band = min(28, max(14, scroll / 40))
        let usableW = max(8, pg.width * 11 / 12)
        guard let pY0 = inkRichBandY(pg, top: top, bottom: h - bot, band: band, width: usableW) else {
            return nil
        }
        let maxDy = Int(CGFloat(scroll) * 0.38)
        var samples: [(take: Int, err: Float)] = []
        var take = 0
        while take <= maxDy {
            let nY0 = top + scroll - take - band
            guard nY0 >= top else { break }
            samples.append((take, bandSAD(pg, ay: pY0, ng, by: nY0, rows: band, width: usableW)))
            take += 2
        }
        guard !samples.isEmpty else { return nil }
        let minErr = samples.map(\.err).min() ?? 1
        guard minErr < 0.085 else { return nil }
        let goodLimit = min(0.085, max(minErr * 1.55, minErr + 0.008))
        var candidates: [(take: Int, err: Float)] = []
        for i in 0..<samples.count {
            let err = samples[i].err
            guard err <= goodLimit else { continue }
            let left = i > 0 ? samples[i - 1].err : Float.greatestFiniteMagnitude
            let right = i + 1 < samples.count ? samples[i + 1].err : Float.greatestFiniteMagnitude
            if err <= left && err <= right { candidates.append(samples[i]) }
        }
        if candidates.isEmpty { candidates = samples.filter { $0.err <= goodLimit } }
        guard let best = candidates.min(by: {
            if $0.take != $1.take { return $0.take < $1.take }
            return $0.err < $1.err
        }), best.take > 2 else { return nil }

        let scale = CGFloat(next.height - chromeTop - chromeBottom) / CGFloat(scroll)
        return max(1, Int((CGFloat(best.take) * scale).rounded()))
    }

    private func inkRichBandY(_ g: GrayImage, top: Int, bottom: Int, band: Int, width: Int) -> Int? {
        guard bottom - top > band + 4 else { return nil }
        let minY = top + (bottom - top) / 3
        var y = bottom - band
        var bestY = y
        var bestInk: Float = -1
        while y >= minY {
            let ink = bandInk(g, y0: y, rows: band, width: width)
            if ink > bestInk {
                bestInk = ink
                bestY = y
            }
            if ink >= 0.045 { return y }
            y -= max(2, band / 3)
        }
        return bestInk >= 0.02 ? bestY : nil
    }

    private func bandInk(_ g: GrayImage, y0: Int, rows: Int, width: Int) -> Float {
        var sum: Float = 0
        var count = 0
        let w = min(width, g.width)
        for r in 0..<rows {
            let base = (y0 + r) * g.width
            var x = 0
            while x < w {
                sum += 1 - g.pixels[base + x]
                x += 2
                count += 1
            }
        }
        return sum / Float(max(count, 1))
    }

    private func bandSAD(
        _ a: GrayImage, ay: Int,
        _ b: GrayImage, by: Int,
        rows: Int,
        width: Int
    ) -> Float {
        var sum: Float = 0
        var count = 0
        let w = min(width, a.width, b.width)
        for r in 0..<rows {
            let ab = (ay + r) * a.width
            let bb = (by + r) * b.width
            var x = 0
            while x < w {
                sum += abs(a.pixels[ab + x] - b.pixels[bb + x])
                x += 2
                count += 1
            }
        }
        return sum / Float(max(count, 1))
    }

    // MARK: - Image helpers

    private struct GrayImage {
        let width: Int
        let height: Int
        let pixels: [Float]
    }

    private struct Profile {
        let rows: Int
        let bins: Int
        let data: [Float]
    }

    private func gray(_ image: CGImage) -> GrayImage? {
        let w = image.width
        let h = image.height
        guard let ctx = CGContext(
            data: nil, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return nil }
        let ptr = data.bindMemory(to: UInt8.self, capacity: w * h)
        var pixels = [Float](repeating: 0, count: w * h)
        for i in 0..<(w * h) { pixels[i] = Float(ptr[i]) / 255 }
        return GrayImage(width: w, height: h, pixels: pixels)
    }

    private func profiles(_ g: GrayImage, y0: Int, y1: Int, bins: Int) -> Profile {
        let lo = max(0, y0)
        let hi = min(g.height, y1)
        let rows = max(0, hi - lo)
        let useBins = max(4, bins - 1) // 忽略右侧滚动条
        var data = [Float](repeating: 0, count: rows * useBins)
        let usableW = max(8, g.width * useBins / bins)
        for y in lo..<hi {
            let base = y * g.width
            let out = (y - lo) * useBins
            for b in 0..<useBins {
                let x0 = b * usableW / useBins
                let x1 = (b + 1) * usableW / useBins
                var sum: Float = 0
                var count = 0
                var x = x0
                while x < x1 {
                    sum += g.pixels[base + x]
                    x += 2
                    count += 1
                }
                data[out + b] = sum / Float(max(count, 1))
            }
        }
        return Profile(rows: rows, bins: useBins, data: data)
    }

    private func ncc(_ a: Profile, at a0: Int, next b: Profile, at2 b0: Int, rows: Int, bins: Int) -> Float {
        let count = rows * a.bins
        guard a0 + rows <= a.rows, b0 + rows <= b.rows, a.bins == b.bins else { return -1 }
        var sumA: Float = 0, sumB: Float = 0
        for r in 0..<rows {
            let pa = (a0 + r) * a.bins
            let pb = (b0 + r) * b.bins
            for k in 0..<a.bins {
                sumA += a.data[pa + k]
                sumB += b.data[pb + k]
            }
        }
        let meanA = sumA / Float(count)
        let meanB = sumB / Float(count)
        var num: Float = 0, denA: Float = 0, denB: Float = 0
        for r in 0..<rows {
            let pa = (a0 + r) * a.bins
            let pb = (b0 + r) * b.bins
            for k in 0..<a.bins {
                let da = a.data[pa + k] - meanA
                let db = b.data[pb + k] - meanB
                num += da * db
                denA += da * da
                denB += db * db
            }
        }
        let den = sqrt(denA * denB)
        guard den > 1e-6 else { return 0 }
        return max(0, min(1, num / den))
    }

    private func fingerprint(_ image: CGImage) -> [Float]? {
        let w = 32
        let h = max(1, Int(CGFloat(image.height) * CGFloat(w) / CGFloat(image.width)))
        guard let ctx = CGContext(
            data: nil, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return nil }
        let ptr = data.bindMemory(to: UInt8.self, capacity: w * h)
        var out = [Float](repeating: 0, count: w * h)
        for i in 0..<(w * h) { out[i] = Float(ptr[i]) / 255 }
        return out
    }

    private func meanAbsDiff(_ a: [Float], _ b: [Float]) -> Float {
        let n = min(a.count, b.count)
        guard n > 0 else { return 1 }
        var sum: Float = 0
        for i in 0..<n { sum += abs(a[i] - b[i]) }
        return sum / Float(n)
    }

    private func downscale(_ image: CGImage, maxWidth: Int) -> CGImage? {
        if image.width <= maxWidth { return image }
        let scale = CGFloat(maxWidth) / CGFloat(image.width)
        let h = max(1, Int(CGFloat(image.height) * scale))
        guard let ctx = CGContext(
            data: nil, width: maxWidth, height: h,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: maxWidth, height: h))
        return ctx.makeImage()
    }

    private func crop(_ image: CGImage, x: Int, y: Int, width: Int, height: Int) -> CGImage? {
        guard x >= 0, y >= 0, width > 0, height > 0,
              x + width <= image.width, y + height <= image.height else { return nil }
        return image.cropping(to: CGRect(x: x, y: y, width: width, height: height))
    }

    private func stackNoOverlap(top: CGImage, bottom: CGImage) throws -> CGImage {
        let width = max(top.width, bottom.width)
        let height = top.height + bottom.height
        guard let ctx = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw StitchError.concatFailed }
        ctx.draw(bottom, in: CGRect(x: 0, y: 0, width: bottom.width, height: bottom.height))
        ctx.draw(top, in: CGRect(x: 0, y: bottom.height, width: top.width, height: top.height))
        guard let out = ctx.makeImage() else { throw StitchError.concatFailed }
        return out
    }

    private func stackWithDarkBlend(top: CGImage, bottom: CGImage, blend: Int) throws -> CGImage {
        let b = max(0, min(blend, top.height - 1, bottom.height - 1))
        if b <= 1 { return try stackNoOverlap(top: top, bottom: bottom) }

        let width = max(top.width, bottom.width)
        let height = top.height + bottom.height - b
        let bpr = width * 4
        guard let ctx = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: bpr,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
              let topBytes = rgba(top),
              let botBytes = rgba(bottom),
              let outData = ctx.data
        else {
            return try stackNoOverlap(top: top, bottom: bottom)
        }

        let out = outData.bindMemory(to: UInt8.self, capacity: bpr * height)
        let tw = top.width, bw = bottom.width, th = top.height

        for y in 0..<(th - b) {
            for x in 0..<width {
                let si = (y * tw + min(x, tw - 1)) * 4
                let di = (y * width + x) * 4
                out[di] = topBytes[si]; out[di+1] = topBytes[si+1]
                out[di+2] = topBytes[si+2]; out[di+3] = topBytes[si+3]
            }
        }
        for i in 0..<b {
            let topRow = th - b + i
            let botRow = i
            let outY = th - b + i
            for x in 0..<width {
                let siT = (topRow * tw + min(x, tw - 1)) * 4
                let siB = (botRow * bw + min(x, bw - 1)) * 4
                let di = (outY * width + x) * 4
                out[di] = min(topBytes[siT], botBytes[siB])
                out[di+1] = min(topBytes[siT+1], botBytes[siB+1])
                out[di+2] = min(topBytes[siT+2], botBytes[siB+2])
                out[di+3] = 255
            }
        }
        let rest = bottom.height - b
        for y in 0..<rest {
            let botRow = y + b
            let outY = th + y
            for x in 0..<width {
                let si = (botRow * bw + min(x, bw - 1)) * 4
                let di = (outY * width + x) * 4
                out[di] = botBytes[si]; out[di+1] = botBytes[si+1]
                out[di+2] = botBytes[si+2]; out[di+3] = botBytes[si+3]
            }
        }
        guard let image = ctx.makeImage() else { throw StitchError.concatFailed }
        return image
    }

    private func rgba(_ image: CGImage) -> [UInt8]? {
        let w = image.width, h = image.height, bpr = w * 4
        guard let ctx = CGContext(
            data: nil, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: bpr,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return nil }
        let ptr = data.bindMemory(to: UInt8.self, capacity: bpr * h)
        return Array(UnsafeBufferPointer(start: ptr, count: bpr * h))
    }
}
