import CoreGraphics
import Foundation

/// 长图拼接引擎
///
/// 流程：
/// 1. 跨帧比较，识别顶部/底部**固定栏**与中间**滚动区**
/// 2. 只在滚动区做一维行指纹重叠匹配（文字/图形接缝）
/// 3. 合成 = 首帧顶栏 + 累积滚动内容 + 末帧底栏；固定栏不重复拼接
public enum StitchEngine {
    public static func stitch(
        images: [CGImage],
        options: StitchOptions = .default,
        fromVideo: Bool = false,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> StitchResult {
        guard images.count >= 2 else { throw StitchError.tooFewImages }
        return try await Task.detached(priority: .userInitiated) {
            try Self.run(images: images, options: options, fromVideo: fromVideo, progress: progress)
        }.value
    }

    private static func run(
        images: [CGImage],
        options: StitchOptions,
        fromVideo: Bool,
        progress: (@Sendable (Double) -> Void)?
    ) throws -> StitchResult {
        progress?(0.04)
        let width = images[0].width
        let frames = try images.map { try normalizeWidth($0, targetWidth: width) }
        progress?(0.08)

        let chrome = detectChrome(frames: frames, options: options)
        progress?(0.12)

            if fromVideo {
            // 录屏：匹配失败跳过，禁止软拼接整页（否则必出重复段）
            let combined = try stitchScrollContent(
                frames,
                chrome: chrome,
                options: options,
                forceJoin: false,
                progress: progress
            )
            progress?(1.0)
            return StitchResult(
                image: combined,
                segments: [combined],
                meta: StitchMeta(
                    inputCount: images.count,
                    segmentCount: 1,
                    outputWidth: combined.width,
                    outputHeight: combined.height,
                    fromVideo: true
                )
            )
        }

        return try stitchScreenshots(frames, chrome: chrome, options: options, progress: progress)
    }

    // MARK: - Chrome detection

    private struct Chrome: Sendable {
        /// 顶部固定栏高度（全分辨率，含状态栏/导航）
        let top: Int
        /// 底部固定栏高度（Home Indicator / Tab）
        let bottom: Int
    }

    /// 跨帧逐行差分：长期不变的顶/底连续行 = 固定栏；中间变化区 = 滚动区
    private static func detectChrome(frames: [CGImage], options: StitchOptions) -> Chrome {
        let matchW = min(frames[0].width, options.matchMaxWidth)
        let grays = frames.prefix(min(frames.count, 12)).compactMap { downscaleGray($0, maxWidth: matchW) }
        guard grays.count >= 2 else {
            let h = frames[0].height
            return Chrome(
                top: Int(CGFloat(h) * options.topCropRatio),
                bottom: Int(CGFloat(h) * options.bottomCropRatio)
            )
        }

        let h = grays[0].height
        let w = grays[0].width
        var rowDiff = [Float](repeating: 0, count: h)
        var pairs = 0

        for i in 1..<grays.count {
            let a = grays[i - 1].pixels
            let b = grays[i].pixels
            let n = min(a.count, b.count)
            guard n >= w * h else { continue }
            for y in 0..<h {
                var sum: Float = 0
                let base = y * w
                for x in 0..<w {
                    sum += abs(a[base + x] - b[base + x])
                }
                rowDiff[y] += sum / Float(w)
            }
            pairs += 1
        }

        if pairs == 0 {
            return Chrome(
                top: Int(CGFloat(frames[0].height) * options.topCropRatio),
                bottom: Int(CGFloat(frames[0].height) * options.bottomCropRatio)
            )
        }
        for y in 0..<h { rowDiff[y] /= Float(pairs) }

        // 阈值取「全局中位差分」的一定比例，避免把大片静止内容误判成顶栏
        let med = percentile(rowDiff, 0.50)
        let threshold = max(options.chromeRowDiff, min(med * 0.35, percentile(rowDiff, 0.15) + 0.01))
        let minChrome = max(4, h / 50)
        let maxChrome = h / 4

        var topSmall = 0
        while topSmall < maxChrome, rowDiff[topSmall] < threshold {
            topSmall += 1
        }
        // 碰到第一个高差分后，允许少量噪声行
        if topSmall < minChrome {
            topSmall = Int(CGFloat(h) * options.topCropRatio)
        }

        var bottomSmall = 0
        while bottomSmall < maxChrome, rowDiff[h - 1 - bottomSmall] < threshold {
            bottomSmall += 1
        }
        if bottomSmall < minChrome {
            bottomSmall = Int(CGFloat(h) * options.bottomCropRatio)
        }

        if topSmall + bottomSmall > h / 2 {
            topSmall = Int(CGFloat(h) * options.topCropRatio)
            bottomSmall = Int(CGFloat(h) * options.bottomCropRatio)
        }

        let scale = CGFloat(frames[0].height) / CGFloat(h)
        return Chrome(
            top: max(1, Int((CGFloat(topSmall) * scale).rounded())),
            bottom: max(1, Int((CGFloat(bottomSmall) * scale).rounded()))
        )
    }

    private static func percentile(_ values: [Float], _ p: Float) -> Float {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let idx = min(sorted.count - 1, max(0, Int(Float(sorted.count - 1) * p)))
        return sorted[idx]
    }

    // MARK: - Scroll stitch

    /// 首帧顶栏 + 滚动内容累积 + 末帧底栏
    private static func stitchScrollContent(
        _ frames: [CGImage],
        chrome: Chrome,
        options: StitchOptions,
        forceJoin: Bool,
        progress: (@Sendable (Double) -> Void)?
    ) throws -> CGImage {
        let w = frames[0].width
        let h0 = frames[0].height
        let scrollH = h0 - chrome.top - chrome.bottom
        guard scrollH > 32 else { throw StitchError.concatFailed }

        // 预计算每帧滚动区行剖面（去掉右侧滚动条列）
        let matchW = min(w, options.matchMaxWidth)
        var rowSigs: [RowProfile] = []
        rowSigs.reserveCapacity(frames.count)
        for frame in frames {
            guard let g = downscaleGray(frame, maxWidth: matchW) else {
                throw StitchError.invalidImage
            }
            let scale = CGFloat(g.height) / CGFloat(frame.height)
            let topS = Int((CGFloat(chrome.top) * scale).rounded())
            let botS = Int((CGFloat(chrome.bottom) * scale).rounded())
            rowSigs.append(rowProfiles(g, y0: topS, y1: g.height - botS, ignoreRightBins: 1))
        }

        guard let firstScroll = crop(
            frames[0],
            x: 0,
            y: chrome.top,
            width: w,
            height: scrollH
        ) else { throw StitchError.concatFailed }
        var scrollCanvas = firstScroll
        // 与「上一张已成功并入」的帧匹配；中间失败帧跳过，由后续帧一次补上位移
        var lastIdx = 0

        for i in 1..<frames.count {
            progress?(0.12 + 0.8 * Double(i) / Double(frames.count))
            let next = frames[i]
            let nextScrollH = next.height - chrome.top - chrome.bottom
            guard nextScrollH > 32 else { continue }

            let gap = i - lastIdx
            // 相邻帧位移通常不大；跨帧补齐时放宽上限
            let maxRatio = min(options.maxOverlapRatio, gap == 1 ? 0.55 : 0.85)

            let matched = matchScrollDy(
                prev: rowSigs[lastIdx],
                next: rowSigs[i],
                maxRatio: maxRatio,
                minScore: 0.72
            ) ?? matchScrollDy(
                prev: rowSigs[lastIdx],
                next: rowSigs[i],
                maxRatio: maxRatio,
                minScore: 0.60
            )

            if let dy = matched {
                if dy <= 1 {
                    lastIdx = i
                    continue
                }
                let dyFull = scaleDy(dy, fromHeight: rowSigs[i].rowCount, toHeight: nextScrollH)
                let roughTake = min(dyFull, nextScrollH)
                // 全分辨率精修 take，消除降采样取整造成的接缝白线
                let take = refineTake(
                    previous: frames[lastIdx],
                    next: next,
                    chrome: chrome,
                    roughTake: roughTake
                )
                // 重叠 2～6 行做保墨融合，抹掉切字白缝
                let blend = min(6, max(2, take / 80))
                if take > 1 {
                    let sliceH = min(take + blend, nextScrollH)
                    let sliceY = next.height - chrome.bottom - sliceH
                    if let slice = crop(next, x: 0, y: sliceY, width: w, height: sliceH) {
                        scrollCanvas = try stackWithSeamBlend(
                            top: scrollCanvas,
                            bottom: slice,
                            blend: min(blend, sliceH - 1)
                        )
                    }
                }
                lastIdx = i
            } else if forceJoin {
                // 仅截图断链场景慎用；录屏失败直接跳过，避免整页重复粘贴
                if let joined = softJoinScroll(
                    canvas: scrollCanvas,
                    next: next,
                    chrome: chrome,
                    options: options,
                    maxNewRatio: 0.22
                ) {
                    scrollCanvas = joined
                    lastIdx = i
                }
            }
            // else: 跳过本帧，等后面更清晰的帧对齐 lastIdx
        }

        // 拼回固定栏
        guard let topBar = crop(frames[0], x: 0, y: 0, width: w, height: chrome.top),
              let bottomBar = crop(
                frames[frames.count - 1],
                x: 0,
                y: frames[frames.count - 1].height - chrome.bottom,
                width: w,
                height: chrome.bottom
              )
        else { throw StitchError.concatFailed }

        var out = try stackNoOverlap(top: topBar, bottom: scrollCanvas)
        out = try stackNoOverlap(top: out, bottom: bottomBar)
        return out
    }

    /// 多模板投票：在 prev 滚动区取多个窗口，到 next 里找接缝，共识位移
    private static func matchScrollDy(
        prev: RowProfile,
        next: RowProfile,
        maxRatio: CGFloat,
        minScore: Float = 0.72
    ) -> Int? {
        let n = min(prev.rowCount, next.rowCount)
        guard n > 24, prev.bins == next.bins else { return nil }

        let win = max(16, n / 8)
        let maxDy = Int(CGFloat(n) * maxRatio)
        let anchors = [n / 2, n * 5 / 8, n * 2 / 3, n * 3 / 4]
            .map { min(n - win - 1, max(0, $0)) }
        let uniqueAnchors = Array(Set(anchors)).sorted()

        var votes: [Int: Float] = [:] // dy → score sum

        for templStart in uniqueAnchors {
            let searchLo = max(0, templStart - maxDy)
            let searchHi = templStart

            var bestScore: Float = -1
            var second: Float = -1
            var bestStart = templStart

            var s = searchHi
            while s >= searchLo {
                let score = profileNCC(prev: prev, prevStart: templStart, next: next, nextStart: s, rows: win)
                if score > bestScore {
                    second = bestScore
                    bestScore = score
                    bestStart = s
                } else if score > second {
                    second = score
                }
                s -= 2
            }

            let r0 = max(searchLo, bestStart - 2)
            let r1 = min(searchHi, bestStart + 2)
            if r0 <= r1 {
                for s in r0...r1 {
                    let score = profileNCC(prev: prev, prevStart: templStart, next: next, nextStart: s, rows: win)
                    if score > bestScore {
                        second = bestScore
                        bestScore = score
                        bestStart = s
                    }
                }
            }

            guard bestScore >= minScore else { continue }
            if second > 0, bestScore - second < 0.02, bestScore < 0.94 { continue }

            let dy = templStart - bestStart
            guard dy >= 0, dy <= maxDy else { continue }
            votes[dy, default: 0] += bestScore
        }

        guard let best = votes.max(by: {
            if $0.value != $1.value { return $0.value < $1.value }
            return $0.key > $1.key // 同分偏小位移，减少重复
        }) else { return nil }

        return best.key
    }

    private static func profileNCC(
        prev: RowProfile,
        prevStart: Int,
        next: RowProfile,
        nextStart: Int,
        rows: Int
    ) -> Float {
        let bins = prev.bins
        let count = rows * bins
        guard prevStart >= 0, nextStart >= 0,
              prevStart + rows <= prev.rowCount,
              nextStart + rows <= next.rowCount else { return -1 }

        var sumT: Float = 0, sumH: Float = 0
        for r in 0..<rows {
            let pb = (prevStart + r) * bins
            let nb = (nextStart + r) * bins
            for k in 0..<bins {
                sumT += prev.data[pb + k]
                sumH += next.data[nb + k]
            }
        }
        let meanT = sumT / Float(count)
        let meanH = sumH / Float(count)
        var num: Float = 0, denT: Float = 0, denH: Float = 0
        for r in 0..<rows {
            let pb = (prevStart + r) * bins
            let nb = (nextStart + r) * bins
            for k in 0..<bins {
                let a = prev.data[pb + k] - meanT
                let b = next.data[nb + k] - meanH
                num += a * b
                denT += a * a
                denH += b * b
            }
        }
        let den = sqrt(denT * denH)
        guard den > 1e-6 else { return 0 }
        return max(0, min(1, num / den))
    }

    private static func scaleDy(_ dy: Int, fromHeight: Int, toHeight: Int) -> Int {
        guard fromHeight > 0 else { return dy }
        return Int((CGFloat(dy) * CGFloat(toHeight) / CGFloat(fromHeight)).rounded())
    }

    private static func softJoinScroll(
        canvas: CGImage,
        next: CGImage,
        chrome: Chrome,
        options: StitchOptions,
        maxNewRatio: CGFloat = 0.22
    ) -> CGImage? {
        let scrollH = next.height - chrome.top - chrome.bottom
        guard scrollH > 32,
              let body = crop(next, x: 0, y: chrome.top, width: next.width, height: scrollH)
        else { return nil }

        guard let cG = downscaleGray(canvas, maxWidth: options.matchMaxWidth),
              let bG = downscaleGray(body, maxWidth: options.matchMaxWidth)
        else { return nil }

        let cSig = rowProfiles(cG, y0: 0, y1: cG.height, ignoreRightBins: 1)
        let bSig = rowProfiles(bG, y0: 0, y1: bG.height, ignoreRightBins: 1)
        let win = max(10, min(36, cSig.rowCount / 18))
        guard cSig.rowCount > win, bSig.rowCount > win * 2 else { return nil }

        let templStart = cSig.rowCount - win
        let maxSearch = min(bSig.rowCount / 2, bSig.rowCount - win)
        var bestScore: Float = -1
        var bestY = 0
        for y in 0...maxSearch {
            let score = profileNCC(prev: cSig, prevStart: templStart, next: bSig, nextStart: y, rows: win)
            if score > bestScore {
                bestScore = score
                bestY = y
            }
        }
        // 必须高置信且新增不超过滚动区一小截，禁止「失败就整页硬贴」
        guard bestScore >= 0.70 else { return nil }

        let overlapSmall = bestY + win
        let scale = CGFloat(body.height) / CGFloat(bG.height)
        let overlap = Int((CGFloat(overlapSmall) * scale).rounded())
        let newH = body.height - overlap
        let maxNew = Int(CGFloat(body.height) * maxNewRatio)
        guard newH > 2, newH <= maxNew,
              let slice = crop(body, x: 0, y: overlap, width: body.width, height: newH)
        else { return nil }
        return try? stackNoOverlap(top: canvas, bottom: slice)
    }

    // MARK: - Screenshots

    private static func stitchScreenshots(
        _ frames: [CGImage],
        chrome: Chrome,
        options: StitchOptions,
        progress: (@Sendable (Double) -> Void)?
    ) throws -> StitchResult {
        // 截图：先按滚动匹配分组，组内增量拼，组间断链
        let matchW = min(frames[0].width, options.matchMaxWidth)
        var sigs: [RowProfile] = []
        for frame in frames {
            guard let g = downscaleGray(frame, maxWidth: matchW) else { throw StitchError.invalidImage }
            let scale = CGFloat(g.height) / CGFloat(frame.height)
            let topS = Int((CGFloat(chrome.top) * scale).rounded())
            let botS = Int((CGFloat(chrome.bottom) * scale).rounded())
            sigs.append(rowProfiles(g, y0: topS, y1: g.height - botS))
        }

        var segments: [[CGImage]] = [[frames[0]]]
        for i in 1..<frames.count {
            progress?(0.15 + 0.7 * Double(i) / Double(frames.count))
            if let dy = matchScrollDy(prev: sigs[i - 1], next: sigs[i], maxRatio: options.maxOverlapRatio),
               dy > 2 {
                // 分数已在 match 内阈值；截图再用 breakThreshold 近似：能匹配即连
                segments[segments.count - 1].append(frames[i])
            } else {
                segments.append([frames[i]])
            }
        }

        progress?(0.9)
        var segmentImages: [CGImage] = []
        for seg in segments {
            if seg.count == 1 {
                segmentImages.append(seg[0])
            } else {
                segmentImages.append(
                    try stitchScrollContent(seg, chrome: chrome, options: options, forceJoin: true, progress: nil)
                )
            }
        }

        let combined: CGImage
        if segmentImages.count == 1 {
            combined = segmentImages[0]
        } else {
            combined = try stackVertically(segmentImages, gap: 24)
        }
        progress?(1.0)

        return StitchResult(
            image: combined,
            segments: segmentImages,
            meta: StitchMeta(
                inputCount: frames.count,
                segmentCount: segmentImages.count,
                outputWidth: combined.width,
                outputHeight: combined.height,
                fromVideo: false
            )
        )
    }

    // MARK: - Gray / row signatures

    private struct GrayImage {
        let width: Int
        let height: Int
        let pixels: [Float] // row-major, top-left origin in memory after draw
    }

    private static func downscaleGray(_ image: CGImage, maxWidth: Int) -> GrayImage? {
        let w = min(image.width, maxWidth)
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
        ctx.interpolationQuality = .low
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return nil }
        let ptr = data.bindMemory(to: UInt8.self, capacity: w * h)
        var pixels = [Float](repeating: 0, count: w * h)
        for i in 0..<(w * h) { pixels[i] = Float(ptr[i]) / 255 }
        return GrayImage(width: w, height: h, pixels: pixels)
    }

    /// 每行横向剖面：若干列桶均值，保留文字/图标的左右结构，匹配仍接近 O(行数)
    private struct RowProfile {
        let bins: Int
        let rowCount: Int
        let data: [Float] // row-major: rowCount * bins
    }

    private static func rowProfiles(
        _ g: GrayImage,
        y0: Int,
        y1: Int,
        bins: Int = 12,
        ignoreRightBins: Int = 0
    ) -> RowProfile {
        let lo = max(0, y0)
        let hi = min(g.height, y1)
        let rows = max(0, hi - lo)
        let useBins = max(4, bins - ignoreRightBins)
        var data = [Float](repeating: 0, count: rows * useBins)
        guard rows > 0 else { return RowProfile(bins: useBins, rowCount: 0, data: []) }
        let w = g.width
        // 右侧 ignore 掉的桶对应系统滚动条，不参与匹配
        let usableW = ignoreRightBins > 0 ? max(8, w * useBins / bins) : w
        for y in lo..<hi {
            let base = y * w
            let outBase = (y - lo) * useBins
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
                data[outBase + b] = sum / Float(max(count, 1))
            }
        }
        return RowProfile(bins: useBins, rowCount: rows, data: data)
    }

    // MARK: - Seam refine / blend

    /// 用「上一帧滚动区底带」vs next 重叠带 SAD 精修 take；并优先落在空白行
    private static func refineTake(
        previous: CGImage,
        next: CGImage,
        chrome: Chrome,
        roughTake: Int
    ) -> Int {
        let scrollH = previous.height - chrome.top - chrome.bottom
        let nextScrollH = next.height - chrome.top - chrome.bottom
        guard roughTake > 4, scrollH > 16, nextScrollH > 16 else { return roughTake }

        let band = min(24, max(12, scrollH / 50))
        // 帧已是 720 宽时不再降采样，避免精修再引入取整误差
        let matchW = min(previous.width, next.width)
        guard let pG = downscaleGray(previous, maxWidth: matchW),
              let nG = downscaleGray(next, maxWidth: matchW)
        else { return roughTake }

        let nScale = CGFloat(nG.height) / CGFloat(next.height)
        let bandS = max(8, Int((CGFloat(band) * nScale).rounded()))
        let topS = Int((CGFloat(chrome.top) * nScale).rounded())
        let botS = Int((CGFloat(chrome.bottom) * nScale).rounded())
        let scrollS = nG.height - topS - botS
        let roughS = Int((CGFloat(roughTake) * nScale).rounded())
        let window = max(16, Int((28 * nScale).rounded()) + 2)

        // 上一帧滚动区底带（与 next 同尺寸时 botS/topS 通用）
        let pTopS = Int((CGFloat(chrome.top) * CGFloat(pG.height) / CGFloat(previous.height)).rounded())
        let pBotS = Int((CGFloat(chrome.bottom) * CGFloat(pG.height) / CGFloat(previous.height)).rounded())
        let pY0 = pG.height - pBotS - bandS
        guard pY0 >= pTopS, scrollS > bandS + 2 else { return roughTake }

        let usableW = max(8, pG.width * 11 / 12)
        var bestTakeS = roughS
        var bestErr = Float.greatestFiniteMagnitude
        var bestGapScore: Float = -1

        let lo = max(2, roughS - window)
        let hi = min(scrollS - 1, roughS + window)
        guard lo <= hi else { return roughTake }

        for takeS in lo...hi {
            // next：新内容上方的重叠带应等于上一帧底带
            let nY0 = topS + scrollS - takeS - bandS
            guard nY0 >= topS, nY0 + bandS <= nG.height - botS else { continue }
            let err = rowBandSAD(
                a: pG, ay: pY0,
                b: nG, by: nY0,
                rows: bandS,
                width: min(usableW, nG.width)
            )
            let cutY = topS + scrollS - takeS
            var gap: Float = 0
            if cutY >= 1, cutY + 1 < nG.height {
                // 切割线附近 3 行平均越白越好
                gap = (rowMean(nG, y: cutY - 1, width: usableW)
                    + rowMean(nG, y: cutY, width: usableW)
                    + rowMean(nG, y: cutY + 1, width: usableW)) / 3
            }

            let better = err < bestErr - 0.0004
                || (abs(err - bestErr) <= 0.0004 && gap > bestGapScore + 0.01)
            if better {
                bestErr = err
                bestTakeS = takeS
                bestGapScore = gap
            }
        }

        // 吸附到更白的切割行（±3）
        var snapped = bestTakeS
        var snapGap = bestGapScore
        for delta in -3...3 {
            let takeS = bestTakeS + delta
            guard takeS >= lo, takeS <= hi else { continue }
            let nY0 = topS + scrollS - takeS - bandS
            guard nY0 >= topS, nY0 + bandS <= nG.height - botS else { continue }
            let err = rowBandSAD(
                a: pG, ay: pY0,
                b: nG, by: nY0,
                rows: bandS,
                width: min(usableW, nG.width)
            )
            guard err <= bestErr * 1.08 else { continue }
            let cutY = topS + scrollS - takeS
            let gap = rowMean(nG, y: cutY, width: usableW)
            if gap > snapGap {
                snapGap = gap
                snapped = takeS
            }
        }

        let refined = Int((CGFloat(snapped) / nScale).rounded())
        return min(max(2, refined), nextScrollH)
    }

    private static func rowBandSAD(
        a: GrayImage, ay: Int,
        b: GrayImage, by: Int,
        rows: Int,
        width: Int
    ) -> Float {
        var sum: Float = 0
        var count = 0
        let w = min(width, a.width, b.width)
        let step = w > 400 ? 2 : 1
        for r in 0..<rows {
            let ab = (ay + r) * a.width
            let bb = (by + r) * b.width
            var x = 0
            while x < w {
                sum += abs(a.pixels[ab + x] - b.pixels[bb + x])
                x += step
                count += 1
            }
        }
        return sum / Float(max(count, 1))
    }

    private static func rowMean(_ g: GrayImage, y: Int, width: Int) -> Float {
        let base = y * g.width
        let w = min(width, g.width)
        var sum: Float = 0
        var count = 0
        var x = 0
        while x < w {
            sum += g.pixels[base + x]
            x += 2
            count += 1
        }
        return sum / Float(max(count, 1))
    }

    /// 短重叠交叉淡化接缝，抹掉 1～2px 白线（位图直写，避免逐像素 fill）
    private static func stackWithSeamBlend(top: CGImage, bottom: CGImage, blend: Int) throws -> CGImage {
        let b = max(0, min(blend, top.height - 1, bottom.height - 1))
        if b <= 1 {
            return try stackNoOverlap(top: top, bottom: bottom)
        }

        let width = max(top.width, bottom.width)
        let height = top.height + bottom.height - b
        let bytesPerRow = width * 4
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
              let topBytes = rgbaUInt8(top),
              let botBytes = rgbaUInt8(bottom),
              let outData = ctx.data
        else {
            return try stackNoOverlap(top: top, bottom: bottom)
        }

        let out = outData.bindMemory(to: UInt8.self, capacity: bytesPerRow * height)
        let tw = top.width
        let bw = bottom.width
        let th = top.height

        // 输出缓冲第一行 = 视觉顶部
        // 1) top 去掉底 b 行
        for y in 0..<(th - b) {
            for x in 0..<width {
                let sx = min(x, tw - 1)
                let si = (y * tw + sx) * 4
                let di = (y * width + x) * 4
                out[di] = topBytes[si]
                out[di + 1] = topBytes[si + 1]
                out[di + 2] = topBytes[si + 2]
                out[di + 3] = topBytes[si + 3]
            }
        }
        // 2) 混合带：白底黑字直接取更暗通道（保留笔画，消灭切缝白线）
        for i in 0..<b {
            let topRow = th - b + i
            let botRow = i
            let outY = th - b + i
            for x in 0..<width {
                let tx = min(x, tw - 1)
                let bx = min(x, bw - 1)
                let siT = (topRow * tw + tx) * 4
                let siB = (botRow * bw + bx) * 4
                let di = (outY * width + x) * 4
                out[di] = min(topBytes[siT], botBytes[siB])
                out[di + 1] = min(topBytes[siT + 1], botBytes[siB + 1])
                out[di + 2] = min(topBytes[siT + 2], botBytes[siB + 2])
                out[di + 3] = 255
            }
        }
        // 3) bottom 去掉顶 b 行
        let bottomRest = bottom.height - b
        let outY0 = th
        for y in 0..<bottomRest {
            let botRow = y + b
            let outY = outY0 + y
            for x in 0..<width {
                let bx = min(x, bw - 1)
                let si = (botRow * bw + bx) * 4
                let di = (outY * width + x) * 4
                out[di] = botBytes[si]
                out[di + 1] = botBytes[si + 1]
                out[di + 2] = botBytes[si + 2]
                out[di + 3] = botBytes[si + 3]
            }
        }

        guard let image = ctx.makeImage() else { throw StitchError.concatFailed }
        return image
    }

    private static func rgbaUInt8(_ image: CGImage) -> [UInt8]? {
        let w = image.width
        let h = image.height
        let bpr = w * 4
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: bpr,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return nil }
        let ptr = data.bindMemory(to: UInt8.self, capacity: bpr * h)
        return Array(UnsafeBufferPointer(start: ptr, count: bpr * h))
    }

    private static func stackNoOverlap(top: CGImage, bottom: CGImage) throws -> CGImage {
        let width = max(top.width, bottom.width)
        let height = top.height + bottom.height
        guard let ctx = makeRGBContext(width: width, height: height) else {
            throw StitchError.concatFailed
        }
        ctx.interpolationQuality = .high
        ctx.draw(bottom, in: CGRect(x: 0, y: 0, width: bottom.width, height: bottom.height))
        ctx.draw(top, in: CGRect(x: 0, y: bottom.height, width: top.width, height: top.height))
        guard let out = ctx.makeImage() else { throw StitchError.concatFailed }
        return out
    }

    private static func stackVertically(_ images: [CGImage], gap: Int) throws -> CGImage {
        let width = images.map(\.width).max() ?? 0
        let height = images.reduce(0) { $0 + $1.height } + gap * max(0, images.count - 1)
        guard let ctx = makeRGBContext(width: width, height: height) else {
            throw StitchError.concatFailed
        }
        ctx.setFillColor(CGColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        var yTop = height
        for (idx, img) in images.enumerated() {
            yTop -= img.height
            ctx.draw(img, in: CGRect(x: (width - img.width) / 2, y: yTop, width: img.width, height: img.height))
            if idx < images.count - 1 { yTop -= gap }
        }
        guard let out = ctx.makeImage() else { throw StitchError.concatFailed }
        return out
    }

    private static func makeRGBContext(width: Int, height: Int) -> CGContext? {
        CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }

    private static func normalizeWidth(_ image: CGImage, targetWidth: Int) throws -> CGImage {
        if image.width == targetWidth { return image }
        let scale = CGFloat(targetWidth) / CGFloat(image.width)
        let h = max(1, Int(CGFloat(image.height) * scale))
        guard let ctx = makeRGBContext(width: targetWidth, height: h) else {
            throw StitchError.invalidImage
        }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: h))
        guard let out = ctx.makeImage() else { throw StitchError.invalidImage }
        return out
    }

    /// 顶左原点裁剪（`CGImage.cropping` 的 y=0 为顶部）
    private static func crop(_ image: CGImage, x: Int, y: Int, width: Int, height: Int) -> CGImage? {
        guard x >= 0, y >= 0, width > 0, height > 0,
              x + width <= image.width, y + height <= image.height else { return nil }
        return image.cropping(to: CGRect(x: x, y: y, width: width, height: height))
    }
}
