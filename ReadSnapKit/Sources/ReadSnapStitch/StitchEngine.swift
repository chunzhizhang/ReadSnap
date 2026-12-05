import Accelerate
import CoreGraphics
import Foundation

/// 长图拼接引擎
///
/// 流程：
/// 1. 跨帧比较，识别顶部/底部**固定栏**与中间**滚动区**
/// 2. 录屏双核：聊天走滚动重叠；正文走相位相关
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

        var chrome = detectChrome(frames: frames, options: options)
        // 截图：底栏若裁进正文末行，后续帧又把该行当重叠跳过 → 永久丢字（如「搬家到…异地去」）
        if !fromVideo {
            chrome = refineChromeAgainstContent(frames[0], chrome: chrome)
        }
        progress?(0.12)

        if fromVideo {
            // 双核：正文→相位；聊天→LiveStitch（慢滚/气泡假峰下旧 chatScroll 易整段重复）
            let scene = classifyVideoScrollScene(frames: frames, chrome: chrome)
            let coreName = scene == .chat ? "chatLive" : "phase"
            fputs("videoScene=\(scene.rawValue) core=\(coreName)\n", stderr)
            let combined: CGImage
            switch scene {
            case .chat:
                combined = try stitchVideoChatLive(frames, progress: progress)
            case .textBody:
                combined = try stitchVideoPhaseCore(frames, chrome: chrome, progress: progress)
            }
            progress?(1.0)
            return StitchResult(
                image: combined,
                segments: [combined],
                meta: StitchMeta(
                    inputCount: images.count,
                    segmentCount: 1,
                    outputWidth: combined.width,
                    outputHeight: combined.height,
                    fromVideo: true,
                    videoScene: scene
                )
            )
        }

        // 截图路径引擎保留（feature flag 只关 UI 入口，§10.3）；恢复时接回动作面板即可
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
        // 与 Live 一致：检测不得小于回退比例（微信输入栏漏进滚动区会假峰重复）
        let floorTop = Int(CGFloat(frames[0].height) * options.topCropRatio)
        let floorBottom = Int(CGFloat(frames[0].height) * options.bottomCropRatio)
        return Chrome(
            top: max(floorTop, max(1, Int((CGFloat(topSmall) * scale).rounded()))),
            bottom: max(floorBottom, max(1, Int((CGFloat(bottomSmall) * scale).rounded())))
        )
    }

    /// 相册导入聊天：离线喂帧进 LiveStitch（Broadcast 同核，顶底裁切更稳）
    private static func stitchVideoChatLive(
        _ frames: [CGImage],
        progress: (@Sendable (Double) -> Void)?
    ) throws -> CGImage {
        let opts = LiveStitchSession.Options(
            maxWidth: min(frames[0].width, 1080),
            topCropRatio: 0.11,
            bottomCropRatio: 0.12,
            dedupThreshold: 0.014,
            minInterval: 0,
            maxScrollHeight: 20_000
        )
        let session = LiveStitchSession(options: opts)
        let n = max(frames.count, 1)
        for (i, frame) in frames.enumerated() {
            session.ingest(frame, now: CFTimeInterval(i))
            progress?(0.15 + 0.8 * Double(i + 1) / Double(n))
        }
        return try session.finish()
    }

    private static func percentile(_ values: [Float], _ p: Float) -> Float {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let idx = min(sorted.count - 1, max(0, Int(Float(sorted.count - 1) * p)))
        return sorted[idx]
    }

    /// 截图底栏常被「跨帧都白」估高，裁进正文末行；后续帧又把该行当重叠跳过 → 永久丢字。
    private static func refineChromeAgainstContent(_ frame: CGImage, chrome: Chrome) -> Chrome {
        let matchW = min(frame.width, 420)
        guard let g = downscaleGray(frame, maxWidth: matchW) else {
            let maxBot = max(6, Int(CGFloat(frame.height) * 0.025))
            return Chrome(top: chrome.top, bottom: min(chrome.bottom, maxBot))
        }
        let scale = CGFloat(g.height) / CGFloat(frame.height)
        let usableW = max(8, g.width * 11 / 12)
        var bottom = chrome.bottom
        let botS = Int((CGFloat(bottom) * scale).rounded())
        let maxBot = max(6, Int(CGFloat(frame.height) * 0.025))

        if botS > 2 {
            let inner = max(0, g.height - botS)
            let probe = min(16, max(4, botS))
            var ink: Float = 0
            for r in 0..<probe {
                let y = min(g.height - 1, inner + r)
                ink += 1 - rowMean(g, y: y, width: usableW)
            }
            ink /= Float(probe)
            // 底栏带里已有正文墨迹，或底栏本身偏高：收到 Home Indicator 量级
            if ink >= 0.025 || bottom > maxBot {
                var blank = 0
                while blank < botS {
                    let y = g.height - 1 - blank
                    if 1 - rowMean(g, y: y, width: usableW) >= 0.03 { break }
                    blank += 1
                }
                let refined = max(2, Int((CGFloat(blank) / scale).rounded()))
                bottom = min(maxBot, max(refined, 2))
            }
        } else {
            bottom = min(bottom, maxBot)
        }

        if chrome.top + bottom > frame.height / 2 {
            return chrome
        }
        return Chrome(top: chrome.top, bottom: bottom)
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
        // 底带匹配用 2×matchMaxWidth；refine 用全宽。两者懒缓存，避免同帧反复 RGBA→Gray。
        let bandMatchW = min(w, max(160, options.matchMaxWidth * 2))
        let frameCount = frames.count
        var rowSigs: [RowProfile] = []
        // 帧级 band 灰度懒缓存（宽≈560）；勿缓存全宽 float（每帧 ~10MB，内存抖动反而变慢）
        var bandGrays: [GrayImage?] = Array(repeating: nil, count: frameCount)
        rowSigs.reserveCapacity(frameCount)
        for frame in frames {
            guard let g = downscaleGray(frame, maxWidth: matchW) else {
                throw StitchError.invalidImage
            }
            let scale = CGFloat(g.height) / CGFloat(frame.height)
            let topS = Int((CGFloat(chrome.top) * scale).rounded())
            let botS = Int((CGFloat(chrome.bottom) * scale).rounded())
            rowSigs.append(rowProfiles(g, y0: topS, y1: g.height - botS, ignoreRightBins: 1))
        }

        func bandGray(_ idx: Int) -> GrayImage? {
            if let g = bandGrays[idx] { return g }
            let g = downscaleGray(frames[idx], maxWidth: bandMatchW)
            bandGrays[idx] = g
            return g
        }

        guard let firstScroll = crop(
            frames[0],
            x: 0,
            y: chrome.top,
            width: w,
            height: scrollH
        ) else { throw StitchError.concatFailed }
        var scrollCanvas = firstScroll
        // 接缝路径对增高画布反复下采样：按宽度缓存，合并后清空
        var canvasGrayByW: [Int: GrayImage] = [:]
        // 与「上一张已成功并入」的帧匹配；中间失败帧跳过，由后续帧一次补上位移
        var lastIdx = 0

        func canvasGray(_ maxWidth: Int) -> GrayImage? {
            let key = min(scrollCanvas.width, maxWidth)
            if let g = canvasGrayByW[key] { return g }
            let g = downscaleGray(scrollCanvas, maxWidth: key)
            if let g { canvasGrayByW[key] = g }
            return g
        }

        func refreshCanvasBandGray() -> GrayImage? { canvasGray(bandMatchW) }
        func invalidateCanvasGray() { canvasGrayByW.removeAll(keepingCapacity: true) }

        for i in 1..<frames.count {
            progress?(0.12 + 0.8 * Double(i) / Double(frames.count))
            let next = frames[i]
            let nextScrollH = next.height - chrome.top - chrome.bottom
            guard nextScrollH > 32 else { continue }

            let gap = i - lastIdx
            // 录屏：默认 adjacentCap≈0.48（相册视频密帧）；Broadcast 关键帧可经 options.videoAdjacentCap 放宽。
            // 截图（forceJoin）仍放宽，用户常半屏以上再截。
            let adjacentCap: CGFloat = forceJoin ? 0.88 : min(0.88, max(0.40, options.videoAdjacentCap))
            let skipCap: CGFloat = forceJoin ? 0.92 : max(0.72, adjacentCap + 0.12)
            let maxRatio = min(options.maxOverlapRatio, gap == 1 ? adjacentCap : skipCap)
            var maxTake = max(2, Int(CGFloat(nextScrollH) * maxRatio))
            // 仅「照片纹理」收紧单帧 take，让大图跨多帧补全；气泡 midCut 不收紧以免丢尾句
            if !forceJoin, canvasEndsMidPhoto(scrollCanvas, canvasGray: canvasGray(360)) {
                maxTake = min(maxTake, max(96, nextScrollH / 4))
            }

            // 画布若收在笔画中间，先裁到上一处空白行，避免半截字 + 整行再贴一次。
            // 截图正文行高常落在 18–28px，过宽会把完整末行（如「搬家到…异地去。」）误判半截删掉。
            if forceJoin, let trimmed = trimTrailingPartialLine(scrollCanvas, maxLook: 56) {
                scrollCanvas = trimmed
                invalidateCanvasGray()
            } else if !forceJoin {
                // 停滚：画布底与 next 底几乎相同 → 无新内容，跳过（仍推进 lastIdx）
                if scrollBottomsNearlyEqual(
                    canvas: scrollCanvas,
                    next: next,
                    chrome: chrome,
                    canvasGray: canvasGray(280)
                ) {
                    lastIdx = i
                    continue
                }
            }

            // 录屏：画布底带优先。截图：全范围搜 + 偏大 take。
            var roughTake: Int?
            if forceJoin {
                roughTake = estimateScreenshotTake(
                    canvas: scrollCanvas,
                    previous: frames[lastIdx],
                    next: next,
                    prevSig: rowSigs[lastIdx],
                    nextSig: rowSigs[i],
                    chrome: chrome,
                    maxTake: maxTake,
                    matchMaxWidth: options.matchMaxWidth,
                    maxRatio: maxRatio
                )
            } else {
                if let band = estimateTakeByBottomBand(
                    previous: frames[lastIdx],
                    next: next,
                    chrome: chrome,
                    maxTake: maxTake,
                    matchMaxWidth: options.matchMaxWidth,
                    maxError: 0.07,
                    previousGray: bandGray(lastIdx),
                    nextGray: bandGray(i)
                ) {
                    roughTake = band.take
                } else if let band = estimateTakeFromCanvas(
                    canvas: scrollCanvas,
                    next: next,
                    chrome: chrome,
                    maxTake: maxTake,
                    matchMaxWidth: options.matchMaxWidth,
                    maxError: 0.065,
                    canvasGray: refreshCanvasBandGray(),
                    nextGray: bandGray(i)
                ) {
                    roughTake = band.take
                } else if let dy = matchScrollDy(
                    prev: rowSigs[lastIdx],
                    next: rowSigs[i],
                    maxRatio: maxRatio,
                    minScore: 0.72
                ) ?? matchScrollDy(
                    prev: rowSigs[lastIdx],
                    next: rowSigs[i],
                    maxRatio: maxRatio,
                    minScore: 0.60
                ) {
                    let voteTake = min(
                        scaleDy(dy, fromHeight: rowSigs[i].rowCount, toHeight: nextScrollH),
                        nextScrollH,
                        maxTake
                    )
                    if let verified = estimateTakeByBottomBand(
                        previous: frames[lastIdx],
                        next: next,
                        chrome: chrome,
                        maxTake: maxTake,
                        matchMaxWidth: options.matchMaxWidth,
                        preferAround: voteTake,
                        maxError: 0.12,
                        previousGray: bandGray(lastIdx),
                        nextGray: bandGray(i)
                    ) {
                        roughTake = verified.take
                    }
                }
            }

            if let roughTake, roughTake > 1 {
                // 录屏：preferLarger 仅截图；偏小 take 防整段重贴
                // refine 保持全宽现场转换（缓存全宽 float 会导致内存抖动变慢）
                var take = refineTake(
                    previous: frames[lastIdx],
                    next: next,
                    chrome: chrome,
                    roughTake: roughTake,
                    preferLargerTake: forceJoin
                )
                take = forceJoin
                    ? min(maxTake, max(take, roughTake - 12))
                    : min(take, roughTake)
                take = snapTakeToWhitespace(
                    next: next,
                    chrome: chrome,
                    take: take,
                    maxDelta: forceJoin ? 36 : 48,
                    allowShrink: forceJoin
                )
                // 仅照片 midCut 做有上限 grow；气泡 midCut 不 grow，避免假阳性把 take 抬飞
                let midPhoto = !forceJoin && canvasEndsMidPhoto(scrollCanvas, canvasGray: canvasGray(360))
                var grewTake = false
                if midPhoto {
                    let grown = growTakeIfSkippedContentMissing(
                        canvas: scrollCanvas,
                        next: next,
                        chrome: chrome,
                        take: take,
                        maxTake: min(maxTake, take + nextScrollH / 6),
                        matchMaxWidth: options.matchMaxWidth
                    )
                    if grown > take {
                        take = grown
                        grewTake = true
                    }
                }
                if take > 1 {
                    if forceJoin {
                        let blend = min(6, max(2, take / 80))
                        let sliceH = min(take + blend, nextScrollH)
                        let sliceY = next.height - chrome.bottom - sliceH
                        if let rawSlice = crop(next, x: 0, y: sliceY, width: w, height: sliceH) {
                            let useBlend = min(blend, rawSlice.height - 1)
                            if seamOverlapMatches(
                                top: scrollCanvas,
                                bottom: rawSlice,
                                blend: useBlend
                            ) {
                                scrollCanvas = try stackWithSeamBlend(
                                    top: scrollCanvas,
                                    bottom: rawSlice,
                                    blend: useBlend
                                )
                                // seam blend 改了接缝像素，整图缓存作废
                                invalidateCanvasGray()
                            } else if var hard = crop(
                                next,
                                x: 0,
                                y: next.height - chrome.bottom - take,
                                width: w,
                                height: take
                            ) {
                                hard = trimOverlappingHead(
                                    canvas: scrollCanvas,
                                    slice: hard,
                                    maxTrim: 72,
                                    canvasGray: canvasGray(360)
                                ) ?? hard
                                if hard.height > 1 {
                                    scrollCanvas = try stackNoOverlap(top: scrollCanvas, bottom: hard)
                                    invalidateCanvasGray()
                                }
                            }
                        }
                    } else {
                        // 视频主路径：seam → trim → append → 重复则回滚；失败也推进 lastIdx
                        var useTake = take
                        let seamCanvasG = canvasGray(300)
                        let seamNextG = bandGray(i).flatMap { abs($0.width - 300) <= 8 ? $0 : nil }
                            ?? downscaleGray(next, maxWidth: 300)
                        let trimCanvasG = canvasGray(360)
                        let tailCanvasG = canvasGray(260)
                        let dupCanvasG = canvasGray(280)
                        func seamPass(_ t: Int) -> Bool {
                            // 小位移免检；大 take / grow 后必须对齐，失败再回退
                            if t <= nextScrollH / 5 { return true }
                            return videoSeamAligned(
                                canvas: scrollCanvas,
                                next: next,
                                chrome: chrome,
                                take: t,
                                canvasGray: seamCanvasG,
                                nextGray: seamNextG
                            )
                        }
                        var seamOK = seamPass(useTake)
                        // 接缝失败：按主路径回退更小 take（含放弃 grow），禁止另开 nearEnd 分支
                        if !seamOK {
                            let retreats = [
                                grewTake ? min(roughTake, take) : nil,
                                max(2, (useTake * 2) / 3),
                                max(2, useTake / 2),
                                max(2, min(roughTake, useTake) * 2 / 3),
                            ].compactMap { $0 }
                            for retry in retreats where retry > 1 && retry < useTake {
                                if seamPass(retry) {
                                    useTake = retry
                                    seamOK = true
                                    break
                                }
                            }
                        }
                        if seamOK,
                           var hard = crop(
                            next,
                            x: 0,
                            y: next.height - chrome.bottom - useTake,
                            width: w,
                            height: useTake
                           ) {
                            hard = trimOverlappingHead(
                                canvas: scrollCanvas,
                                slice: hard,
                                maxTrim: max(120, nextScrollH / 5),
                                canvasGray: trimCanvasG
                            ) ?? hard
                            if hard.height > max(8, useTake / 10) {
                                let before = scrollCanvas
                                // 贴前拦截：新片已在画布近尾出现过 → 不追加（防整泡重贴）
                                if sliceAlreadyInCanvasTail(
                                    canvas: before,
                                    slice: hard,
                                    lookBack: min(before.height, max(600, nextScrollH)),
                                    canvasGray: tailCanvasG
                                ) {
                                    // skip
                                } else {
                                    let merged = try stackNoOverlap(top: scrollCanvas, bottom: hard)
                                    if appendedRegionDuplicatesTail(
                                        before: before,
                                        after: merged,
                                        beforeGray: dupCanvasG
                                    ) {
                                        scrollCanvas = before
                                    } else {
                                        scrollCanvas = merged
                                        invalidateCanvasGray()
                                    }
                                }
                            }
                        }
                        // 不变式：无论追加成败，lastIdx 前进，禁止卡死
                    }
                }
                lastIdx = i
            } else if roughTake != nil {
                // 位移 ≤1：画面几乎没动
                lastIdx = i
            } else if forceJoin {
                // 截图：置信不足 → 报错，禁止低分 softJoin 硬拼出漏段长图（§10.3 失败防线）
                throw StitchError.unreliableMatch
            } else {
                // 录屏估 take 失败：推进 lastIdx，由后续帧一次补位移
                lastIdx = i
            }
        }

        // 录屏：全程未能并入任何后续帧 → 不可靠，保留原素材不产出假长图
        if !forceJoin, frames.count >= 2, lastIdx == 0 {
            throw StitchError.unreliableMatch
        }

        // 正文残影/重复行清理。录屏去重覆盖更深，但只裁「后块」且要求近邻重复。
        scrollCanvas = removePartialLineGhosts(scrollCanvas)
        let seamLook = forceJoin ? scrollCanvas.height : min(scrollCanvas.height, 2200)
        scrollCanvas = removeDuplicateLineSeams(scrollCanvas, lookBack: seamLook)
        if forceJoin {
            scrollCanvas = removeDuplicateBlocks(
                scrollCanvas,
                maxBlock: min(280, scrollCanvas.height / 4),
                searchHeight: min(1600, scrollCanvas.height)
            )
        } else {
            // 录屏：全高近邻去重（中段也会整泡重贴，不能只扫末 2k）
            scrollCanvas = removeDuplicateBlocks(
                scrollCanvas,
                maxBlock: min(220, scrollCanvas.height / 5),
                searchHeight: scrollCanvas.height,
                adjacentOnly: true
            )
            scrollCanvas = removeDuplicateBlocks(
                scrollCanvas,
                maxBlock: min(120, scrollCanvas.height / 8),
                searchHeight: scrollCanvas.height,
                adjacentOnly: true
            )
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

    // MARK: - Video dual-core (phase for text; chat keeps pre-ed97945 scroll)

    private static func classifyVideoScrollScene(frames: [CGImage], chrome: Chrome) -> VideoScrollScene {
        guard frames.count >= 2 else { return .textBody }
        var indices: [Int] = [0]
        if frames.count > 2 { indices.append(frames.count / 3) }
        if frames.count > 3 { indices.append(frames.count / 2) }
        if frames.count > 4 { indices.append(frames.count * 2 / 3) }
        indices.append(frames.count - 1)
        indices = Array(Set(indices)).sorted()

        var chat = 0
        var text = 0
        for i in indices {
            switch scoreScrollLayout(frames[i], chrome: chrome) {
            case .chat: chat += 1
            case .textBody: text += 1
            }
        }
        // 必须明显偏聊天才切换；平票/偏弱一律正文（含不确定）
        if chat >= 2, chat > text { return .chat }
        return .textBody
    }


    private static func stitchVideoPhaseCore(
        _ frames: [CGImage],
        chrome: Chrome,
        progress: (@Sendable (Double) -> Void)?
    ) throws -> CGImage {
        guard frames.count >= 2 else { throw StitchError.tooFewImages }
        let w = frames[0].width
        let h = frames[0].height
        let matchW = min(w, 360)
        var grays: [GrayImage] = []
        grays.reserveCapacity(frames.count)
        for f in frames {
            guard let g = downscaleGray(f, maxWidth: matchW) else { throw StitchError.invalidImage }
            grays.append(g)
        }
        let scale = CGFloat(grays[0].height) / CGFloat(h)
        let sticky = detectStickyRows(grays: Array(grays.prefix(min(8, grays.count))), thresh: 0.012)
        var stickyTop = Int((CGFloat(sticky.top) / scale).rounded())
        var stickyBot = Int((CGFloat(sticky.bot) / scale).rounded())
        // 检测过弱时回退 chrome；检测值过小也并上 chrome
        if stickyTop < max(8, chrome.top / 2) { stickyTop = chrome.top }
        if h - stickyBot < max(8, chrome.bottom / 2) { stickyBot = h - chrome.bottom }
        if stickyBot - stickyTop < h * 3 / 10 {
            stickyTop = chrome.top
            stickyBot = h - chrome.bottom
        }
        let activeH = stickyBot - stickyTop
        guard activeH > 64 else { throw StitchError.concatFailed }
        fputs("phase sticky=[\(stickyTop),\(stickyBot)) active=\(activeH)\n", stderr)

        guard var canvas = crop(frames[0], x: 0, y: 0, width: w, height: stickyBot) else {
            throw StitchError.concatFailed
        }
        let cx0 = w * 20 / 100
        let cx1 = w * 80 / 100
        var prevIdx = 0
        var aging = 0
        var stitches = 0

        for i in 1..<frames.count {
            progress?(0.15 + 0.8 * Double(i) / Double(frames.count))
            let dyInfo = phaseCorrelateDy(
                prev: frames[prevIdx],
                curr: frames[i],
                stickyTop: stickyTop,
                stickyBot: stickyBot,
                x0: cx0,
                x1: cx1
            )
            var dy = dyInfo.dy
            var resp = dyInfo.response
            var source = "phase"

            // 相位偶发负峰/弱峰（水印、大位移）：正向 MAD 兜底，避免跳帧后用过小 dy 漏段
            let needMad = dy < 4 || resp < 0.12 || (i - prevIdx > 1 && dy < activeH / 5)
            if needMad {
                let mad = bandMadDy(
                    prev: frames[prevIdx],
                    curr: frames[i],
                    stickyTop: stickyTop,
                    stickyBot: stickyBot,
                    x0: cx0,
                    x1: cx1,
                    maxDy: activeH - 8
                )
                if mad.dy >= 4, mad.diff < 0.085 {
                    let takeMad = dy < 4 || mad.dy > dy + 24 || (resp < 0.12 && mad.diff < 0.05)
                    if takeMad {
                        dy = mad.dy
                        resp = 1 / (mad.diff + 1e-3)
                        source = "mad"
                    }
                }
            }

            // 正向滚动：内容上移，底部露出新内容
            if dy < 4 || resp < 0.08 {
                fputs(
                    String(format: "phase skip low i=%d prev=%d dy=%d resp=%.2f\n", i, prevIdx, dy, resp),
                    stderr
                )
                aging += 1
                if aging > 20 {
                    prevIdx = i
                    aging = 0
                }
                continue
            }
            if dy >= activeH - 4 {
                fputs(
                    String(format: "phase skip big i=%d prev=%d dy=%d active=%d\n", i, prevIdx, dy, activeH),
                    stderr
                )
                prevIdx = i
                aging = 0
                continue
            }
            let y0 = stickyBot - dy
            guard y0 >= stickyTop,
                  let strip = crop(frames[i], x: 0, y: y0, width: w, height: dy),
                  strip.height > 1
            else {
                fputs(
                    String(format: "phase skip crop i=%d prev=%d dy=%d y0=%d\n", i, prevIdx, dy, y0),
                    stderr
                )
                prevIdx = i
                aging = 0
                continue
            }
            canvas = try stackNoOverlap(top: canvas, bottom: strip)
            stitches += 1
            if source == "mad" || i - prevIdx > 1 {
                fputs(
                    String(
                        format: "phase append i=%d prev=%d dy=%d src=%@ resp=%.1f outH=%d\n",
                        i, prevIdx, dy, source as NSString, resp, canvas.height
                    ),
                    stderr
                )
            }
            prevIdx = i
            aging = 0
        }
        fputs("phase stitches=\(stitches) outH=\(canvas.height)\n", stderr)
        if stitches == 0 { throw StitchError.unreliableMatch }
        // 末帧底栏（若尚未包含）
        if chrome.bottom > 8,
           let bot = crop(frames[frames.count - 1], x: 0, y: h - chrome.bottom, width: w, height: chrome.bottom) {
            canvas = try stackNoOverlap(top: canvas, bottom: bot)
        }
        return canvas
    }


    private static func detectStickyRows(grays: [GrayImage], thresh: Float) -> (top: Int, bot: Int) {
        guard let g0 = grays.first, grays.count >= 2 else {
            return (0, grays.first?.height ?? 0)
        }
        let h = g0.height
        var accum = [Float](repeating: 0, count: h)
        for i in 1..<grays.count {
            let a = grays[i - 1]
            let b = grays[i]
            let w = min(a.width, b.width)
            for y in 0..<h {
                var sum: Float = 0
                var n = 0
                let ab = y * a.width
                let bb = y * b.width
                var x = 0
                while x < w {
                    sum += abs(a.pixels[ab + x] - b.pixels[bb + x])
                    x += 2
                    n += 1
                }
                accum[y] += sum / Float(max(n, 1))
            }
        }
        let inv = 1 / Float(grays.count - 1)
        for y in 0..<h { accum[y] *= inv }
        var top = 0
        while top < h, accum[top] < thresh { top += 1 }
        var bot = h
        while bot > top, accum[bot - 1] < thresh { bot -= 1 }
        return (top, bot)
    }

    /// 中心条带 1D 相位相关（行均值），返回正向滚动 dy（新内容高度）与响应。
    private static func phaseCorrelateDy(
        prev: CGImage,
        curr: CGImage,
        stickyTop: Int,
        stickyBot: Int,
        x0: Int,
        x1: Int
    ) -> (dy: Int, response: Float) {
        let matchW = min(prev.width, 320)
        guard let pg = downscaleGray(prev, maxWidth: matchW),
              let cg = downscaleGray(curr, maxWidth: matchW)
        else { return (0, 0) }
        let scale = CGFloat(pg.height) / CGFloat(prev.height)
        let y0 = Int((CGFloat(stickyTop) * scale).rounded())
        let y1 = Int((CGFloat(stickyBot) * scale).rounded())
        let xa = Int((CGFloat(x0) * scale).rounded())
        let xb = Int((CGFloat(x1) * scale).rounded())
        guard y1 - y0 > 32, xb - xa > 8 else { return (0, 0) }

        let prevProf = bandRowMeans(pg, y0: y0, y1: y1, x0: xa, x1: xb)
        let currProf = bandRowMeans(cg, y0: y0, y1: y1, x0: xa, x1: xb)
        let (shift, resp) = phaseCorrelate1D(prev: prevProf, curr: currProf)
        // shift > 0：curr 相对 prev 向下移 → 画面内容上滚 → 底部新内容约 shift
        let dyFull = Int((CGFloat(shift) / scale).rounded())
        return (dyFull, resp)
    }

    private static func bandRowMeans(_ g: GrayImage, y0: Int, y1: Int, x0: Int, x1: Int) -> [Float] {
        var out = [Float](repeating: 0, count: max(0, y1 - y0))
        let lo = max(0, x0), hi = min(g.width, x1)
        for y in y0..<y1 {
            var sum: Float = 0
            var n = 0
            let base = y * g.width
            var x = lo
            while x < hi {
                sum += g.pixels[base + x]
                x += 2
                n += 1
            }
            out[y - y0] = sum / Float(max(n, 1))
        }
        return out
    }

    private static func phaseCorrelate1D(prev: [Float], curr: [Float]) -> (shift: Int, response: Float) {
        let n = min(prev.count, curr.count)
        guard n >= 32 else { return (0, 0) }
        var a = Array(prev.prefix(n))
        var b = Array(curr.prefix(n))
        let meanA = a.reduce(0, +) / Float(n)
        let meanB = b.reduce(0, +) / Float(n)
        for i in 0..<n {
            a[i] -= meanA
            b[i] -= meanB
        }
        // Hanning
        for i in 0..<n {
            let w = Float(0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(max(n - 1, 1))))
            a[i] *= w
            b[i] *= w
        }
        let log2n = Int(ceil(log2(Double(n))))
        let N = 1 << max(log2n, 5)
        var pa = [Float](repeating: 0, count: N)
        var pb = [Float](repeating: 0, count: N)
        for i in 0..<n { pa[i] = a[i]; pb[i] = b[i] }

        let setup = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(N), vDSP_DFT_Direction.FORWARD)!
        defer { vDSP_DFT_DestroySetup(setup) }
        var ar = pa, ai = [Float](repeating: 0, count: N)
        var br = pb, bi = [Float](repeating: 0, count: N)
        var Ar = [Float](repeating: 0, count: N)
        var Ai = [Float](repeating: 0, count: N)
        var Br = [Float](repeating: 0, count: N)
        var Bi = [Float](repeating: 0, count: N)
        vDSP_DFT_Execute(setup, &ar, &ai, &Ar, &Ai)
        vDSP_DFT_Execute(setup, &br, &bi, &Br, &Bi)

        // Cross-power: Fa * conj(Fb) / |Fa*conj(Fb)|
        var Cr = [Float](repeating: 0, count: N)
        var Ci = [Float](repeating: 0, count: N)
        for k in 0..<N {
            let rr = Ar[k] * Br[k] + Ai[k] * Bi[k]
            let ii = Ai[k] * Br[k] - Ar[k] * Bi[k]
            let mag = sqrt(rr * rr + ii * ii) + 1e-12
            Cr[k] = rr / mag
            Ci[k] = ii / mag
        }
        let isetup = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(N), vDSP_DFT_Direction.INVERSE)!
        defer { vDSP_DFT_DestroySetup(isetup) }
        var corrR = [Float](repeating: 0, count: N)
        var corrI = [Float](repeating: 0, count: N)
        vDSP_DFT_Execute(isetup, &Cr, &Ci, &corrR, &corrI)

        var peakIdx = 0
        var peak: Float = -Float.greatestFiniteMagnitude
        var bestPosIdx = -1
        var bestPos: Float = -Float.greatestFiniteMagnitude
        let half = N / 2
        for i in 0..<N {
            let v = corrR[i]
            if v > peak {
                peak = v
                peakIdx = i
            }
            // 只认正向位移（内容上滚）；负峰多为水印/纹理别名
            if i >= 1, i <= half, v > bestPos {
                bestPos = v
                bestPosIdx = i
            }
        }
        var chosen = peakIdx
        var chosenPeak = peak
        let globalShift = peakIdx > half ? peakIdx - N : peakIdx
        if globalShift <= 0, bestPosIdx >= 0 {
            chosen = bestPosIdx
            chosenPeak = bestPos
        } else if globalShift < 0, bestPosIdx >= 0, bestPos > peak * 0.45 {
            chosen = bestPosIdx
            chosenPeak = bestPos
        }
        var side: Float = 0
        for i in 0..<N where i != chosen {
            side += abs(corrR[i])
        }
        side /= Float(max(N - 1, 1))
        let response = chosenPeak / (side + 1e-12)
        var shift = chosen
        if shift > half { shift -= N }
        // shift>0：curr 相对 prev 下移 ≡ 内容上滚 ≡ 底部新露出 shift 行（与列采样 MAD 同号）
        return (shift, response)
    }

    /// 中心条带行均值 MAD，只搜正向 dy（正文核相位失败时的兜底）。
    private static func bandMadDy(
        prev: CGImage,
        curr: CGImage,
        stickyTop: Int,
        stickyBot: Int,
        x0: Int,
        x1: Int,
        maxDy: Int
    ) -> (dy: Int, diff: Float) {
        let matchW = min(prev.width, 320)
        guard let pg = downscaleGray(prev, maxWidth: matchW),
              let cg = downscaleGray(curr, maxWidth: matchW)
        else { return (0, 1) }
        let scale = CGFloat(pg.height) / CGFloat(prev.height)
        let y0 = Int((CGFloat(stickyTop) * scale).rounded())
        let y1 = Int((CGFloat(stickyBot) * scale).rounded())
        let xa = Int((CGFloat(x0) * scale).rounded())
        let xb = Int((CGFloat(x1) * scale).rounded())
        let active = y1 - y0
        guard active > 32, xb - xa > 8 else { return (0, 1) }
        let prevProf = bandRowMeans(pg, y0: y0, y1: y1, x0: xa, x1: xb)
        let currProf = bandRowMeans(cg, y0: y0, y1: y1, x0: xa, x1: xb)
        let n = min(prevProf.count, currProf.count)
        let maxS = min(n - 24, max(1, Int((CGFloat(maxDy) * scale).rounded())))
        guard maxS >= 2 else { return (0, 1) }

        var bestDy = 0
        var bestDiff: Float = 1
        var dy = 2
        while dy <= maxS {
            let len = n - dy
            var sum: Float = 0
            var k = 0
            while k < len {
                sum += abs(prevProf[k + dy] - currProf[k])
                k += 1
            }
            let avg = sum / Float(len)
            if avg < bestDiff {
                bestDiff = avg
                bestDy = dy
            }
            dy += (dy < 40 ? 1 : 2)
        }
        // 峰值附近细化
        let lo = max(2, bestDy - 3)
        let hi = min(maxS, bestDy + 3)
        for d in lo...hi {
            let len = n - d
            guard len > 16 else { continue }
            var sum: Float = 0
            for k in 0..<len { sum += abs(prevProf[k + d] - currProf[k]) }
            let avg = sum / Float(len)
            if avg < bestDiff {
                bestDiff = avg
                bestDy = d
            }
        }
        let dyFull = Int((CGFloat(bestDy) / scale).rounded())
        return (dyFull, bestDiff)
    }


    private enum LayoutScore {
        case chat
        case textBody
    }

    /// 单帧布局投票：灰底+左右泡 → 聊天；大面积近白+规律墨迹行 → 正文。
    private static func scoreScrollLayout(_ frame: CGImage, chrome: Chrome) -> LayoutScore {
        let matchW = min(frame.width, 320)
        guard let g = downscaleGray(frame, maxWidth: matchW), g.height > 60 else {
            return .textBody
        }
        let scale = CGFloat(g.height) / CGFloat(frame.height)
        let topS = min(g.height / 3, max(0, Int((CGFloat(chrome.top) * scale).rounded())))
        let botS = min(g.height / 3, max(0, Int((CGFloat(chrome.bottom) * scale).rounded())))
        let y0 = topS + 4
        let y1 = max(y0 + 8, g.height - botS - 4)
        guard y1 > y0 + 20 else { return .textBody }

        let w = g.width
        let usableW = max(8, w * 11 / 12)
        let lx0 = w * 12 / 100, lx1 = w * 42 / 100
        let rx0 = w * 48 / 100, rx1 = w * 78 / 100

        var chatBg = 0
        var nearWhite = 0
        var greenish = 0
        var brightPad = 0
        var inkRows = 0
        let step = max(2, (y1 - y0) / 48)
        var y = y0
        while y < y1 {
            let m = rowMean(g, y: y, width: usableW)
            let v = rowVariance(g, y: y, width: usableW)
            if isChatBackgroundMean(m, variance: v) { chatBg += 1 }
            if m > 0.94 && v < 0.004 { nearWhite += 1 }
            if 1 - m >= 0.05 { inkRows += 1 }

            let lm = rowMeanRange(g, y: y, x0: lx0, x1: lx1)
            let rm = rowMeanRange(g, y: y, x0: rx0, x1: rx1)
            let rv = rowVarianceRange(g, y: y, x0: rx0, x1: rx1)
            let lv = rowVarianceRange(g, y: y, x0: lx0, x1: lx1)
            // 右绿泡：中暗低方差；左白泡：很亮
            if rm > 0.28 && rm < 0.84 && rv < 0.055 { greenish += 1 }
            if lm > 0.92 && lv < 0.055 { brightPad += 1 }
            y += step
        }

        let samples = max(1, (y1 - y0) / step)
        // 聊天：灰底 + 双色泡体同时出现
        if chatBg >= max(4, samples / 8),
           greenish >= 3,
           brightPad >= 2 {
            return .chat
        }
        // 正文：近白底占主导，且缺少聊天气泡信号
        if nearWhite >= max(6, samples / 3),
           chatBg <= 2,
           greenish <= 2 {
            return .textBody
        }
        // 不确定 → 正文
        return .textBody
    }

    /// 聊天灰底（非白/绿气泡）。

    /// 聊天灰底（非白/绿气泡）。
    private static func isChatBackgroundMean(_ mean: Float, variance: Float) -> Bool {
        mean > 0.86 && mean < 0.97 && variance < 0.0028
    }

    /// 气泡纯色切面：绿泡偏暗、白泡偏亮，横向方差都低。
    private static func isSolidBubbleRow(mean: Float, variance: Float) -> Bool {
        guard variance < 0.0035 else { return false }
        // 绿泡 / 深色块
        if mean < 0.86 { return true }
        // 白泡（比灰底更亮）
        if mean > 0.97 { return true }
        return false
    }

    /// 左右分区探测：全宽方差会被「灰底+彩泡」抬高，必须看泡体窗口。
    private static func probeBubbleWindows(
        _ g: GrayImage,
        y: Int,
        width: Int
    ) -> (mean: Float, variance: Float)? {
        let w = min(width, g.width)
        guard w > 32, y >= 0, y < g.height else { return nil }
        // 收信泡偏左、发信泡偏右（避开最右头像带）
        let windows: [(Int, Int)] = [
            (w * 12 / 100, w * 42 / 100),
            (w * 48 / 100, w * 78 / 100)
        ]
        var best: (Float, Float)?
        for (x0, x1) in windows {
            let m = rowMeanRange(g, y: y, x0: x0, x1: x1)
            let v = rowVarianceRange(g, y: y, x0: x0, x1: x1)
            if isSolidBubbleRow(mean: m, variance: v) {
                return (m, v)
            }
            // 记下方差最低的窗口，供半截字旁的垫色判断
            if best == nil || v < best!.1 {
                best = (m, v)
            }
        }
        return best.map { ($0.0, $0.1) }
    }

    private static func rowIsSolidBubblePad(_ g: GrayImage, y: Int, width: Int) -> Bool {
        guard let p = probeBubbleWindows(g, y: y, width: width) else { return false }
        return isSolidBubbleRow(mean: p.mean, variance: p.variance)
    }

    private static func rowIsChatBackground(_ g: GrayImage, y: Int, width: Int) -> Bool {
        // 灰底应左右都是灰；用全宽即可
        let m = rowMean(g, y: y, width: width)
        let v = rowVariance(g, y: y, width: width)
        return isChatBackgroundMean(m, variance: v)
    }

    /// 画布底是否切在照片纹理（高方差），用于收紧 take / 有限 grow。
    private static func canvasEndsMidPhoto(_ canvas: CGImage, canvasGray: GrayImage? = nil) -> Bool {
        let matchW = min(canvas.width, 360)
        let g = canvasGray.flatMap { abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? downscaleGray(canvas, maxWidth: matchW)
        guard let g, g.height > 20 else { return false }
        let usableW = max(8, g.width * 11 / 12)
        let bottom = g.height - 1
        if rowIsChatBackground(g, y: bottom, width: usableW) { return false }
        if rowIsSolidBubblePad(g, y: bottom, width: usableW) { return false }
        var varSum: Float = 0
        let n = min(10, bottom + 1)
        for i in 0..<n {
            varSum += rowVariance(g, y: bottom - i, width: usableW)
        }
        // 明显高于正文/泡体，避免小说页误判
        return varSum / Float(n) >= 0.018
    }

    /// 新片是否已在画布近尾出现（整泡/卡片被 take 再贴一次）。
    /// 阈值从严：聊天灰底/相似泡易假阳，宁可漏拦也不要丢真内容。
    private static func sliceAlreadyInCanvasTail(
        canvas: CGImage,
        slice: CGImage,
        lookBack: Int,
        canvasGray: GrayImage? = nil
    ) -> Bool {
        guard slice.height > 48, canvas.height > slice.height + 40, lookBack > 80 else { return false }
        let matchW = min(canvas.width, slice.width, 260)
        let cG = canvasGray.flatMap { abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? downscaleGray(canvas, maxWidth: matchW)
        guard let cG,
              let sG = downscaleGray(slice, maxWidth: matchW),
              sG.height > 20, cG.height > 40
        else { return false }
        let scale = CGFloat(sG.height) / CGFloat(slice.height)
        let usableW = max(8, min(cG.width, sG.width) * 11 / 12)
        let probe = min(40, max(20, sG.height / 3))
        // 片中探针；要求探针本身有墨迹，避免灰缝互匹配
        let by = min(max(0, sG.height / 4), max(0, sG.height - probe - 2))
        let probeInk = bandInk(sG, y0: by, rows: probe, width: usableW)
        guard probeInk >= 0.03 else { return false }
        let lookS = min(cG.height - probe - 4, max(40, Int((CGFloat(lookBack) * scale).rounded())))
        let yHi = cG.height - probe - 2
        let yLo = max(0, cG.height - lookS)
        guard yHi > yLo else { return false }
        var y = yHi
        var hits = 0
        while y >= yLo {
            let ncc = rowBandNCC(a: cG, ay: y, b: sG, by: by, rows: probe, width: usableW)
            let err = rowBandSAD(a: cG, ay: y, b: sG, by: by, rows: probe, width: usableW)
            if ncc >= 0.945 && err < 0.04 {
                hits += 1
                if hits >= 2 { return true }
            }
            y -= 5
        }
        return false
    }

    /// 新追加段与追加前画布底是否高度重复。
    private static func appendedRegionDuplicatesTail(
        before: CGImage,
        after: CGImage,
        beforeGray: GrayImage? = nil
    ) -> Bool {
        let added = after.height - before.height
        guard added > 24, before.height > added + 16 else { return false }
        let matchW = min(before.width, after.width, 280)
        let bG = beforeGray.flatMap { abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? downscaleGray(before, maxWidth: matchW)
        guard let bG,
              let aG = downscaleGray(after, maxWidth: matchW)
        else { return false }
        let scale = CGFloat(aG.height) / CGFloat(after.height)
        let addedS = max(12, Int((CGFloat(added) * scale).rounded()))
        let usableW = max(8, min(bG.width, aG.width) * 11 / 12)
        guard aG.height > addedS + 4, bG.height > addedS + 4 else { return false }
        // after 末段 vs before 末段（同高）
        let rows = min(addedS, 120, bG.height / 3)
        let err = rowBandSAD(
            a: bG, ay: bG.height - rows,
            b: aG, by: aG.height - rows,
            rows: rows,
            width: usableW
        )
        let ncc = rowBandNCC(
            a: bG, ay: bG.height - rows,
            b: aG, by: aG.height - rows,
            rows: rows,
            width: usableW
        )
        // 也对比 after 末段 vs before 中更靠上、与 added 对齐的位置
        let prevY = max(0, bG.height - addedS)
        let err2 = rowBandSAD(
            a: bG, ay: prevY,
            b: aG, by: aG.height - rows,
            rows: min(rows, bG.height - prevY),
            width: usableW
        )
        let ncc2 = rowBandNCC(
            a: bG, ay: prevY,
            b: aG, by: aG.height - rows,
            rows: min(rows, bG.height - prevY),
            width: usableW
        )
        // 新片探针是否在 before 近尾已出现（从严）
        let probe = min(32, max(16, addedS / 3))
        let by = aG.height - addedS + min(8, addedS / 6)
        var hit = false
        if by >= 0, by + probe <= aG.height,
           bandInk(aG, y0: by, rows: probe, width: usableW) >= 0.03 {
            let searchLo = max(0, bG.height - min(bG.height, addedS + max(120, addedS)))
            var y = bG.height - probe - 2
            while y >= searchLo {
                let score = rowBandNCC(a: bG, ay: y, b: aG, by: by, rows: probe, width: usableW)
                if score >= 0.94 {
                    hit = true
                    break
                }
                y -= 4
            }
        }
        return (err < 0.04 && ncc >= 0.88) || (err2 < 0.045 && ncc2 >= 0.86) || hit
    }

    /// 录屏接缝：画布底带应匹配 next 在切口上方的条带。
    private static func videoSeamAligned(
        canvas: CGImage,
        next: CGImage,
        chrome: Chrome,
        take: Int,
        canvasGray: GrayImage? = nil,
        nextGray: GrayImage? = nil
    ) -> Bool {
        let matchW = min(canvas.width, next.width, 300)
        let cG = canvasGray.flatMap { abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? downscaleGray(canvas, maxWidth: matchW)
        let nG = nextGray.flatMap { abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? downscaleGray(next, maxWidth: matchW)
        guard let cG, let nG,
              cG.height > 24, nG.height > 24, take > 1
        else { return false }
        let nScale = CGFloat(nG.height) / CGFloat(next.height)
        let nTop = Int((CGFloat(chrome.top) * nScale).rounded())
        let nBot = Int((CGFloat(chrome.bottom) * nScale).rounded())
        let takeS = Int((CGFloat(take) * nScale).rounded())
        let band = min(22, max(12, cG.height / 70))
        let usableW = max(8, min(cG.width, nG.width) * 11 / 12)
        let cY0 = cG.height - band
        let nY0 = nG.height - nBot - takeS - band
        guard cY0 >= 0, nY0 >= nTop else { return false }
        let err = rowBandSAD(a: cG, ay: cY0, b: nG, by: nY0, rows: band, width: usableW)
        let ncc = rowBandNCC(a: cG, ay: cY0, b: nG, by: nY0, rows: band, width: usableW)
        return err < 0.07 || ncc >= 0.78
    }

    /// 画布底与 next 滚动区底几乎相同 → 停滚无新内容。
    private static func scrollBottomsNearlyEqual(
        canvas: CGImage,
        next: CGImage,
        chrome: Chrome,
        canvasGray: GrayImage? = nil,
        nextGray: GrayImage? = nil
    ) -> Bool {
        let matchW = min(canvas.width, next.width, 280)
        let nG = nextGray.flatMap { abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? downscaleGray(next, maxWidth: matchW)
        let cG = canvasGray.flatMap { abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? nG.flatMap { downscaleGray(canvas, maxWidth: $0.width) }
        guard let nG, let cG,
              cG.height > 40, nG.height > 40
        else { return false }
        let nScale = CGFloat(nG.height) / CGFloat(next.height)
        let nBot = Int((CGFloat(chrome.bottom) * nScale).rounded())
        let band = min(28, max(14, cG.height / 60))
        let usableW = max(8, min(cG.width, nG.width) * 11 / 12)
        let cY0 = cG.height - band
        let nY0 = nG.height - nBot - band
        guard cY0 >= 0, nY0 >= 0 else { return false }
        let err = rowBandSAD(a: cG, ay: cY0, b: nG, by: nY0, rows: band, width: usableW)
        let ncc = rowBandNCC(a: cG, ay: cY0, b: nG, by: nY0, rows: band, width: usableW)
        // 聊天灰底易假阳：要求更严
        return err < 0.022 || ncc >= 0.97
    }

    /// 去掉大段重复块（图+气泡整段被 take 多拼一次）。
    /// adjacentOnly：只裁与前块间隙不大的后块，避免远距误伤独特尾句。
    private static func removeDuplicateBlocks(
        _ canvas: CGImage,
        maxBlock: Int,
        searchHeight: Int,
        adjacentOnly: Bool = false
    ) -> CGImage {
        let matchW = min(canvas.width, 300)
        guard let g = downscaleGray(canvas, maxWidth: matchW),
              g.height > maxBlock + 40,
              maxBlock >= 64
        else { return canvas }
        let scale = CGFloat(g.height) / CGFloat(canvas.height)
        let usableW = max(8, g.width * 11 / 12)
        let blockMaxS = max(36, Int((CGFloat(maxBlock) * scale).rounded()))
        // 白泡文字带常约 70–100px，灰度图上可能只有 ~20 行
        let blockMinS = max(18, min(blockMaxS - 4, Int((36 * scale).rounded())))
        let searchS = min(g.height - 4, max(blockMaxS * 2, Int((CGFloat(searchHeight) * scale).rounded())))
        // 近邻重贴：整泡+灰缝再贴一次时间隙可达 ~200px；阈值偏严防误伤
        let scoreHit: Float = adjacentOnly ? (maxBlock <= 180 ? 0.88 : 0.90) : (maxBlock <= 180 ? 0.93 : 0.94)
        let maxGapS = adjacentOnly ? max(24, Int((240 * scale).rounded())) : Int.max

        var cutRanges: [(lo: Int, hi: Int)] = []
        // 从底部往上找：后块（新贴）与更早同高块高度相似 → 裁掉后块
        var y = g.height - blockMinS
        var probes = 0
        let maxProbes = adjacentOnly ? 400 : 64
        while y - blockMinS > g.height - searchS, probes < maxProbes {
            probes += 1
            // 固定几种块高，避免每个 y 扫全范围
            let heights = [
                blockMaxS,
                max(blockMinS, blockMaxS * 2 / 3),
                max(blockMinS, blockMaxS / 2),
                blockMinS
            ]
            var found = false
            for h in heights where h <= y {
                var ink: Float = 0
                let sample = min(10, max(1, h / 4))
                for i in 0..<sample {
                    ink += 1 - rowMean(g, y: y - h + i * (h / max(sample, 1)), width: usableW)
                }
                // 白泡正文墨迹偏淡
                if ink / Float(max(sample, 1)) < 0.018 { continue }
                // 跳过照片纹理带，避免天空自相似被当成重贴裁掉
                var varSum: Float = 0
                let vSample = min(8, h)
                for i in 0..<vSample {
                    varSum += rowVariance(g, y: y - h + i * (h / max(vSample, 1)), width: usableW)
                }
                if varSum / Float(max(vSample, 1)) >= 0.016 { continue }

                var bestX = -1
                var bestScore: Float = 0
                let xHi = y - h - 4
                // 近邻模式：优先在后块上方一小段内搜（整泡紧挨重贴）
                let nearLo = adjacentOnly ? max(0, y - h - maxGapS - h) : max(0, y - searchS)
                let xLo = max(0, nearLo)
                var x = xHi
                while x >= xLo {
                    let score = rowBandNCC(
                        a: g, ay: x,
                        b: g, by: y - h,
                        rows: h,
                        width: usableW
                    )
                    if score > bestScore {
                        bestScore = score
                        bestX = x
                    }
                    if score >= 0.97 { break }
                    x -= 3
                }
                if bestX >= 0, bestScore >= scoreHit {
                    let gap = (y - h) - (bestX + h)
                    if adjacentOnly, gap > maxGapS { continue }
                    // 近邻：裁掉「前块之后 → 后块末」含中间残片；否则只裁后块
                    let cutLoS = adjacentOnly ? (bestX + h) : (y - h)
                    let cutHiS = y
                    let lo = Int((CGFloat(cutLoS) / scale).rounded())
                    let hi = Int((CGFloat(cutHiS) / scale).rounded())
                    if hi > lo + 16 {
                        cutRanges.append((lo, min(hi, canvas.height)))
                    }
                    y = bestX + h - 4
                    found = true
                    break
                }
            }
            if !found { y -= max(6, blockMinS / 3) }
        }

        guard !cutRanges.isEmpty else { return canvas }
        var merged: [(lo: Int, hi: Int)] = []
        for r in cutRanges.sorted(by: { $0.lo < $1.lo }) {
            if let last = merged.last, r.lo <= last.hi + 2 {
                merged[merged.count - 1] = (last.lo, max(last.hi, r.hi))
            } else {
                merged.append(r)
            }
        }
        var keep: [(lo: Int, hi: Int)] = []
        var cursor = 0
        for r in merged {
            if r.lo > cursor { keep.append((cursor, r.lo)) }
            cursor = max(cursor, r.hi)
        }
        if cursor < canvas.height { keep.append((cursor, canvas.height)) }
        let pieces = keep.compactMap { range -> CGImage? in
            let h = range.hi - range.lo
            guard h > 0 else { return nil }
            return crop(canvas, x: 0, y: range.lo, width: canvas.width, height: h)
        }
        guard let first = pieces.first else { return canvas }
        var out = first
        for p in pieces.dropFirst() {
            if let stacked = try? stackNoOverlap(top: out, bottom: p) {
                out = stacked
            }
        }
        return out
    }

    /// 去掉接缝附近「几乎相同的两行」：录屏 take 偏大时常见整行重复（如 K学堂 行）。
    private static func removeDuplicateLineSeams(_ canvas: CGImage, lookBack: Int) -> CGImage {
        let matchW = min(canvas.width, 540)
        guard let g = downscaleGray(canvas, maxWidth: matchW), g.height > 60 else { return canvas }
        let scale = CGFloat(g.height) / CGFloat(canvas.height)
        let usableW = max(8, g.width * 11 / 12)
        let lookS = min(g.height - 4, max(40, Int((CGFloat(lookBack) * scale).rounded())))
        let yStart = max(4, g.height - lookS)

        let lineMin = max(8, Int((18 * scale).rounded()))
        // 聊天气泡整行（含内边距）常高于正文行
        let lineMax = max(lineMin + 4, Int((110 * scale).rounded()))
        // 聊天气泡内重复行之间常夹着短纯色垫，gap 要放宽
        let gapMax = max(10, Int((48 * scale).rounded()))

        // 用左右泡体窗口判纯色，避免全宽「灰底+彩泡」抬高方差
        func rowHasTextInk(_ yy: Int) -> Bool {
            if let p = probeBubbleWindows(g, y: yy, width: usableW),
               isSolidBubbleRow(mean: p.mean, variance: p.variance) {
                return false
            }
            if rowIsChatBackground(g, y: yy, width: usableW) { return false }
            let m = rowMean(g, y: yy, width: usableW)
            let v = rowVariance(g, y: yy, width: usableW)
            // 正文：够暗或窗口内有结构
            if 1 - m >= 0.04 { return true }
            if let p = probeBubbleWindows(g, y: yy, width: usableW), p.variance >= 0.004 {
                return true
            }
            return v >= 0.006
        }

        var cutRanges: [(lo: Int, hi: Int)] = []
        var y = yStart
        while y + lineMin * 2 + 4 < g.height {
            if !rowHasTextInk(y) {
                y += 2
                continue
            }
            var run1 = 0
            while y + run1 < g.height, run1 < lineMax + 8, rowHasTextInk(y + run1) {
                run1 += 1
            }
            guard run1 >= lineMin, run1 <= lineMax else {
                y += max(2, run1)
                continue
            }

            var removed = false
            for gap in 0...gapMax {
                let y2 = y + run1 + gap
                guard y2 + lineMin < g.height else { break }
                var run2 = 0
                while y2 + run2 < g.height, run2 < lineMax + 8, rowHasTextInk(y2 + run2) {
                    run2 += 1
                }
                guard run2 >= lineMin, run2 <= lineMax else { continue }
                // 行高接近才比内容
                guard abs(run1 - run2) <= max(6, min(run1, run2) / 2) else { continue }
                let rows = min(run1, run2)
                let score = rowBandNCC(
                    a: g, ay: y,
                    b: g, by: y2,
                    rows: rows,
                    width: usableW
                )
                if score >= 0.80 {
                    // 删上一行（常为上一帧残留），保留后一行
                    let lo = Int((CGFloat(y) / scale).rounded())
                    let hi = Int((CGFloat(y + run1 + gap) / scale).rounded())
                    if hi > lo + 2 {
                        cutRanges.append((lo, min(hi, canvas.height)))
                    }
                    y = y2
                    removed = true
                    break
                }
            }
            if !removed { y += max(2, run1) }
        }

        guard !cutRanges.isEmpty else { return canvas }
        var merged: [(lo: Int, hi: Int)] = []
        for r in cutRanges.sorted(by: { $0.lo < $1.lo }) {
            if let last = merged.last, r.lo <= last.hi + 2 {
                merged[merged.count - 1] = (last.lo, max(last.hi, r.hi))
            } else {
                merged.append(r)
            }
        }
        var keep: [(lo: Int, hi: Int)] = []
        var cursor = 0
        for r in merged {
            if r.lo > cursor { keep.append((cursor, r.lo)) }
            cursor = max(cursor, r.hi)
        }
        if cursor < canvas.height { keep.append((cursor, canvas.height)) }
        let pieces = keep.compactMap { range -> CGImage? in
            let h = range.hi - range.lo
            guard h > 0 else { return nil }
            return crop(canvas, x: 0, y: range.lo, width: canvas.width, height: h)
        }
        guard let first = pieces.first else { return canvas }
        var out = first
        for p in pieces.dropFirst() {
            if let stacked = try? stackNoOverlap(top: out, bottom: p) {
                out = stacked
            }
        }
        return out
    }

    /// 去掉接缝处「半截字 + 下方完整同行」的残影
    private static func removePartialLineGhosts(_ canvas: CGImage) -> CGImage {
        // 用更高分辨率做半截行检测，过小会把字脚差异放大
        let matchW = min(canvas.width, 540)
        guard let g = downscaleGray(canvas, maxWidth: matchW), g.height > 80 else { return canvas }
        let scale = CGFloat(g.height) / CGFloat(canvas.height)
        let usableW = max(8, g.width * 11 / 12)

        var cutRanges: [(lo: Int, hi: Int)] = [] // full-res y ranges to delete
        let partialMin = max(6, Int((12 * scale).rounded()))
        let partialMax = max(partialMin + 1, Int((30 * scale).rounded()))
        var y = 8
        while y + partialMax * 2 + 4 < g.height {
            let ink = 1 - rowMean(g, y: y, width: usableW)
            if ink < 0.045 {
                y += 2
                continue
            }
            // 量这段墨迹厚度
            var run = 0
            while y + run < g.height, 1 - rowMean(g, y: y + run, width: usableW) >= 0.035 {
                run += 1
                if run > partialMax + 6 { break }
            }
            if run >= partialMin, run <= partialMax {
                // 下方小间隙后，与完整行的上半或下半比对（半截可能是字头或字脚）
                let gapMax = max(6, Int((22 * scale).rounded()))
                let lineMax = max(run + 2, Int((56 * scale).rounded()))
                var matched = false
                for gap in 0...gapMax {
                    let y2 = y + run + gap
                    guard y2 + run < g.height else { break }
                    // 完整行墨迹厚度
                    var fullRun = 0
                    while y2 + fullRun < g.height,
                          1 - rowMean(g, y: y2 + fullRun, width: usableW) >= 0.03,
                          fullRun < lineMax {
                        fullRun += 1
                    }
                    // 完整行应明显更厚，避免误删正常行距
                    guard fullRun >= run + max(2, run / 4) else { continue }
                    var bestNCC: Float = -1
                    for offset in 0...(fullRun - run) {
                        let score = rowBandNCC(
                            a: g, ay: y,
                            b: g, by: y2 + offset,
                            rows: run,
                            width: usableW
                        )
                        if score > bestNCC { bestNCC = score }
                        if bestNCC > 0.93 { break }
                    }
                    // 结构高度相似即视为半截残影（亮度差时 SAD 会偏高）
                    if bestNCC >= 0.85 {
                        let lo = Int((CGFloat(y) / scale).rounded())
                        let hi = Int((CGFloat(y + run + gap) / scale).rounded())
                        if hi > lo + 2 {
                            cutRanges.append((lo, min(hi, canvas.height)))
                        }
                        y = y2
                        matched = true
                        break
                    }
                }
                if matched { continue }
            }
            y += max(2, run)
        }

        // 若灰度缓冲是底朝上，半截残影会表现为「长行在前、短行在后」
        y = 8
        while y + partialMax * 2 + 4 < g.height {
            if 1 - rowMean(g, y: y, width: usableW) < 0.045 {
                y += 2
                continue
            }
            var run = 0
            while y + run < g.height, 1 - rowMean(g, y: y + run, width: usableW) >= 0.035 {
                run += 1
                if run > Int((56 * scale).rounded()) + 4 { break }
            }
            let lineMin = partialMax + max(2, partialMax / 4)
            if run >= lineMin {
                let gapMax = max(6, Int((22 * scale).rounded()))
                for gap in 0...gapMax {
                    let y2 = y + run + gap
                    guard y2 + partialMin < g.height else { break }
                    var shortRun = 0
                    while y2 + shortRun < g.height,
                          1 - rowMean(g, y: y2 + shortRun, width: usableW) >= 0.035 {
                        shortRun += 1
                        if shortRun > partialMax + 6 { break }
                    }
                    guard shortRun >= partialMin, shortRun <= partialMax,
                          run >= shortRun + max(2, shortRun / 4)
                    else { continue }
                    var bestNCC: Float = -1
                    for offset in 0...(run - shortRun) {
                        let score = rowBandNCC(
                            a: g, ay: y2,
                            b: g, by: y + offset,
                            rows: shortRun,
                            width: usableW
                        )
                        if score > bestNCC { bestNCC = score }
                        if bestNCC > 0.93 { break }
                    }
                    if bestNCC >= 0.90 {
                        let lo = Int((CGFloat(y2) / scale).rounded())
                        let hi = Int((CGFloat(y2 + shortRun) / scale).rounded())
                        if hi > lo + 2 {
                            cutRanges.append((lo, min(hi, canvas.height)))
                        }
                        y = y2 + shortRun
                        break
                    }
                }
            }
            y += max(2, run)
        }

        // 短行整行重复（如「思想。」贴了两次）
        y = 8
        while y + 40 < g.height {
            if 1 - rowMean(g, y: y, width: usableW) < 0.045 {
                y += 2
                continue
            }
            var run = 0
            while y + run < g.height, 1 - rowMean(g, y: y + run, width: usableW) >= 0.035 {
                run += 1
                if run > partialMax + 8 { break }
            }
            // 含接近完整行高的重复（录屏接缝常见「顾不得…K学堂」整行贴两次）
            let shortMax = max(partialMax, Int((64 * scale).rounded()))
            if run >= partialMin, run <= shortMax {
                let gapMax = max(4, Int((18 * scale).rounded()))
                for gap in 0...gapMax {
                    let y2 = y + run + gap
                    guard y2 + run <= g.height else { break }
                    var run2 = 0
                    while y2 + run2 < g.height, 1 - rowMean(g, y: y2 + run2, width: usableW) >= 0.035 {
                        run2 += 1
                        if run2 > shortMax + 4 { break }
                    }
                    guard abs(run2 - run) <= max(2, run / 5) else { continue }
                    let rows = min(run, run2)
                    let score = rowBandNCC(
                        a: g, ay: y,
                        b: g, by: y2,
                        rows: rows,
                        width: usableW
                    )
                    if score >= 0.90 {
                        // 删后一行或较短一行，避免留下半截
                        let dropFirst = run <= run2
                        let loY = dropFirst ? y : y2
                        let dropRun = dropFirst ? run : run2
                        let gapDrop = dropFirst ? gap : 0
                        let lo = Int((CGFloat(loY) / scale).rounded())
                        let hi = Int((CGFloat(loY + dropRun + gapDrop) / scale).rounded())
                        if hi > lo + 2 {
                            cutRanges.append((lo, min(hi, canvas.height)))
                        }
                        y = y2 + run2
                        break
                    }
                }
            }
            y += max(2, run)
        }

        guard !cutRanges.isEmpty else { return canvas }
        // 合并区间后重建
        var merged: [(lo: Int, hi: Int)] = []
        for r in cutRanges.sorted(by: { $0.lo < $1.lo }) {
            if let last = merged.last, r.lo <= last.hi + 2 {
                merged[merged.count - 1] = (last.lo, max(last.hi, r.hi))
            } else {
                merged.append(r)
            }
        }
        var keep: [(lo: Int, hi: Int)] = []
        var cursor = 0
        for r in merged {
            if r.lo > cursor { keep.append((cursor, r.lo)) }
            cursor = max(cursor, r.hi)
        }
        if cursor < canvas.height { keep.append((cursor, canvas.height)) }
        guard !keep.isEmpty else { return canvas }

        let pieces = keep.compactMap { range -> CGImage? in
            let h = range.hi - range.lo
            guard h > 0 else { return nil }
            return crop(canvas, x: 0, y: range.lo, width: canvas.width, height: h)
        }
        guard let first = pieces.first else { return canvas }
        var out = first
        for p in pieces.dropFirst() {
            if let stacked = try? stackNoOverlap(top: out, bottom: p) {
                out = stacked
            }
        }
        return out
    }

    /// 多模板投票：在 prev 滚动区取多个窗口，到 next 里找接缝，共识位移
    private static func matchScrollDy(
        prev: RowProfile,
        next: RowProfile,
        maxRatio: CGFloat,
        minScore: Float = 0.72,
        includeBottomAnchors: Bool = false
    ) -> Int? {
        matchScrollLink(
            prev: prev,
            next: next,
            maxRatio: maxRatio,
            minScore: minScore,
            includeBottomAnchors: includeBottomAnchors
        )?.dy
    }

    /// 同 `matchScrollDy`，额外返回投票权重（用于自动排序边权）
    private static func matchScrollLink(
        prev: RowProfile,
        next: RowProfile,
        maxRatio: CGFloat,
        minScore: Float = 0.72,
        includeBottomAnchors: Bool = false
    ) -> (dy: Int, score: Float)? {
        let n = min(prev.rowCount, next.rowCount)
        guard n > 24, prev.bins == next.bins else { return nil }

        let win = max(16, n / 8)
        let maxDy = Int(CGFloat(n) * maxRatio)
        // 中部锚点覆盖小位移；截图常滚半屏以上，重叠只在「上帧底 ↔ 下帧顶」，
        // 必须加底部锚点，否则会投出偏小假 dy，整段正文被吃掉（如第 3 点）。
        var anchors = [n / 2, n * 5 / 8, n * 2 / 3, n * 3 / 4]
        if includeBottomAnchors {
            anchors += [n * 5 / 6, n * 7 / 8, n - win - 2]
        }
        let uniqueAnchors = Array(Set(anchors.map { min(n - win - 1, max(0, $0)) })).sorted()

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

            let isBottomAnchor = includeBottomAnchors && templStart >= (n * 4 / 5)
            let scoreFloor: Float = isBottomAnchor ? max(minScore, 0.82) : minScore
            let uniqGap: Float = isBottomAnchor ? 0.05 : 0.02
            guard bestScore >= scoreFloor else { continue }
            if second > 0, bestScore - second < uniqGap, bestScore < 0.94 { continue }

            let dy = templStart - bestStart
            guard dy >= 0, dy <= maxDy else { continue }
            votes[dy, default: 0] += bestScore
        }

        guard let best = votes.max(by: {
            if $0.value != $1.value { return $0.value < $1.value }
            return $0.key > $1.key // 同分偏小位移，减少重复
        }) else { return nil }

        return (best.key, best.value)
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

    /// 截图专用：全范围底带/画布估计 + 投票，误差接近时偏大 take，避免中部假缝吃掉正文。
    private static func estimateScreenshotTake(
        canvas: CGImage,
        previous: CGImage,
        next: CGImage,
        prevSig: RowProfile,
        nextSig: RowProfile,
        chrome: Chrome,
        maxTake: Int,
        matchMaxWidth: Int,
        maxRatio: CGFloat
    ) -> Int? {
        let nextScrollH = next.height - chrome.top - chrome.bottom
        var candidates: [(take: Int, err: Float, source: String)] = []

        // 阅读 App 截图常在状态栏下有半透明残影，匹配顶缘要更松
        let relaxedChrome = Chrome(top: chrome.top + max(24, chrome.top / 3), bottom: chrome.bottom)

        for (label, errCap, ch) in [
            ("canvas", Float(0.14), chrome),
            ("canvas-soft", Float(0.22), chrome),
            ("canvas-inset", Float(0.22), relaxedChrome)
        ] as [(String, Float, Chrome)] {
            if let band = estimateTakeFromCanvas(
                canvas: canvas,
                next: next,
                chrome: ch,
                maxTake: maxTake,
                matchMaxWidth: matchMaxWidth,
                preferLargerTake: true,
                maxError: errCap
            ) {
                candidates.append((band.take, band.err, label))
            }
        }
        for (label, errCap, ch) in [
            ("bottom", Float(0.14), chrome),
            ("bottom-soft", Float(0.22), chrome),
            ("bottom-inset", Float(0.22), relaxedChrome)
        ] as [(String, Float, Chrome)] {
            if let band = estimateTakeByBottomBand(
                previous: previous,
                next: next,
                chrome: ch,
                maxTake: maxTake,
                matchMaxWidth: matchMaxWidth,
                preferAround: nil,
                maxError: errCap,
                preferLargerTake: true
            ) {
                candidates.append((band.take, band.err, label))
            }
        }

        if let dy = matchScrollDy(
            prev: prevSig,
            next: nextSig,
            maxRatio: maxRatio,
            minScore: 0.60,
            includeBottomAnchors: true
        ) ?? matchScrollDy(
            prev: prevSig,
            next: nextSig,
            maxRatio: maxRatio,
            minScore: 0.48,
            includeBottomAnchors: true
        ) {
            let voteTake = min(
                scaleDy(dy, fromHeight: nextSig.rowCount, toHeight: nextScrollH),
                nextScrollH,
                maxTake
            )
            if let verified = estimateTakeByBottomBand(
                previous: previous,
                next: next,
                chrome: chrome,
                maxTake: maxTake,
                matchMaxWidth: matchMaxWidth,
                preferAround: voteTake,
                maxError: 0.22,
                preferLargerTake: true
            ) {
                candidates.append((verified.take, verified.err, "vote-band"))
            } else if let verified = estimateTakeByBottomBand(
                previous: previous,
                next: next,
                chrome: relaxedChrome,
                maxTake: maxTake,
                matchMaxWidth: matchMaxWidth,
                preferAround: voteTake,
                maxError: 0.22,
                preferLargerTake: true
            ) {
                candidates.append((verified.take, verified.err, "vote-inset"))
            } else {
                // 裸投票不可靠：仅当 take 足够大才纳入，避免中部假缝
                if voteTake >= max(120, maxTake * 2 / 5) {
                    candidates.append((voteTake, 0.11, "vote"))
                }
            }
        }

        if let softTake = estimateTakeBySoftJoin(
            canvas: canvas,
            next: next,
            chrome: chrome,
            maxTake: maxTake,
            matchMaxWidth: matchMaxWidth
        ) {
            candidates.append((softTake.take, softTake.err, "soft"))
        }
        if let softTake = estimateTakeBySoftJoin(
            canvas: canvas,
            next: next,
            chrome: relaxedChrome,
            maxTake: maxTake,
            matchMaxWidth: matchMaxWidth
        ) {
            candidates.append((softTake.take, softTake.err, "soft-inset"))
        }

        guard !candidates.isEmpty else { return nil }

        // 正文页小 take 常因行结构相似而 SAD/NCC「更好」，不能只围着 minErr 挑。
        // 策略：绝对误差过关的候选里，优先较大 take；若存在明显更大且仍可接受的，用它。
        let hardOK = candidates.filter { $0.err <= 0.12 }
        let softOK = candidates.filter { $0.err <= 0.18 }
        let basePool = softOK.isEmpty ? candidates : softOK
        guard var best = basePool.max(by: { $0.take < $1.take }) else { return nil }
        if let solid = hardOK.max(by: { $0.take < $1.take }),
           solid.take >= best.take * 4 / 5 {
            // 高置信大 take 优先
            best = solid.take >= best.take ? solid : best
        }
        // 若最大 take 明显大于高置信小 take，且误差仍可接受，取大者
        if let largest = softOK.max(by: { $0.take < $1.take }),
           let tight = (hardOK.isEmpty ? softOK : hardOK).min(by: { $0.err < $1.err }),
           largest.take >= tight.take + max(80, maxTake / 5),
           largest.err <= 0.17 {
            best = largest
        }
        var take = min(max(2, best.take), maxTake)
        // 若「视为重叠而跳过」的 next 顶段其实不在画布里，说明 take 偏小，向上扩展
        take = growTakeIfSkippedContentMissing(
            canvas: canvas,
            next: next,
            chrome: chrome,
            take: take,
            maxTake: maxTake,
            matchMaxWidth: matchMaxWidth
        )
        return take
    }

    /// 多探针校验：被跳过的 next 顶段是否真在画布里。高分辨率下单探针易假阳，导致「第二日…」整段丢失。
    private static func growTakeIfSkippedContentMissing(
        canvas: CGImage,
        next: CGImage,
        chrome: Chrome,
        take: Int,
        maxTake: Int,
        matchMaxWidth: Int,
        strictMissing: Bool = false
    ) -> Int {
        let scrollH = next.height - chrome.top - chrome.bottom
        guard take > 1, take < scrollH - 8 else { return take }
        let skippedH = scrollH - take
        // 跳过不足约 8% 屏高：重叠合理
        guard skippedH > max(24, scrollH / 12) else { return take }

        guard let body = crop(next, x: 0, y: chrome.top, width: next.width, height: scrollH)
        else { return take }

        let matchW = min(canvas.width, max(160, matchMaxWidth * 2))
        guard let cG = downscaleGray(canvas, maxWidth: matchW) else { return take }
        let cSig = rowProfiles(cG, y0: 0, y1: cG.height, ignoreRightBins: 1)

        // 带宽随分辨率缩放（在全分辨率像素上取，再随灰度图缩小）
        let band = min(48, max(20, skippedH / 8))
        // 在跳过区内取 3 个探针：避开最顶残影，覆盖中上/中/中下
        let margins = max(band, skippedH / 10)
        var probeYs: [Int] = []
        if skippedH > band + margins * 2 {
            probeYs = [
                margins,
                max(margins, (skippedH - band) / 2),
                max(margins, skippedH - band - margins / 2)
            ]
        } else {
            probeYs = [max(0, skippedH - band - 4)]
        }
        probeYs = Array(Set(probeYs)).sorted()

        func probeScore(at bandY: Int) -> Float {
            guard bandY >= 0, bandY + band <= body.height,
                  let probe = crop(body, x: 0, y: bandY, width: body.width, height: band),
                  let pG = downscaleGray(probe, maxWidth: matchW)
            else { return -1 }
            let pSig = rowProfiles(pG, y0: 0, y1: pG.height, ignoreRightBins: 1)
            let rows = min(pSig.rowCount, max(10, pSig.rowCount))
            guard rows >= 8, cSig.rowCount > rows else { return -1 }
            // 重叠应在画布偏下部；搜底 60% 降低与文首假配
            let searchLo = max(0, cSig.rowCount * 2 / 5)
            let searchHi = cSig.rowCount - rows
            guard searchLo <= searchHi else { return -1 }
            var best: Float = -1
            for y in stride(from: searchLo, through: searchHi, by: 2) {
                let score = profileNCC(
                    prev: cSig, prevStart: y,
                    next: pSig, nextStart: 0,
                    rows: rows
                )
                if score > best { best = score }
                if best >= 0.94 { break }
            }
            return best
        }

        let scores = probeYs.map { probeScore(at: $0) }.filter { $0 >= 0 }
        guard !scores.isEmpty else { return take }

        // 多数探针高置信才认「已在画布」；正文页 NCC 假阳很常见
        // 照片纹理（天空）更易假阳，strict 时抬高门槛
        let hit = scores.filter { $0 >= (strictMissing ? 0.93 : 0.90) }.count
        let strong = scores.filter { $0 >= (strictMissing ? 0.96 : 0.93) }.count
        let avg = scores.reduce(0, +) / Float(scores.count)
        let covered: Bool
        if strictMissing {
            covered = strong >= 2 && hit >= scores.count && avg >= 0.94
        } else {
            covered = strong >= 1 && hit >= (scores.count + 1) / 2 && avg >= 0.88
        }
        if covered { return take }

        // 缺失：提到「重叠约 12%～18%」对应的 take；按屏高比例，避免绝对像素阈值在高分屏失效
        let target = min(
            maxTake,
            max(
                take + max(scrollH / 8, skippedH * 2 / 3),
                Int(CGFloat(scrollH) * 0.86)
            )
        )

        // 逐步加大，直到多探针重新判定「已覆盖」或到 target
        var grown = take
        let step = max(scrollH / 40, 24)
        while grown + step <= maxTake {
            grown += step
            let newSkipped = scrollH - grown
            if newSkipped <= band + scrollH / 20 {
                return min(maxTake, max(grown, target))
            }
            let ys: [Int] = {
                let m = max(band, newSkipped / 10)
                if newSkipped > band + m * 2 {
                    return Array(Set([
                        m,
                        max(m, (newSkipped - band) / 2),
                        max(m, newSkipped - band - m / 2)
                    ])).sorted()
                }
                return [max(0, newSkipped - band - 4)]
            }()
            let sc = ys.map { probeScore(at: $0) }.filter { $0 >= 0 }
            let h = sc.filter { $0 >= 0.90 }.count
            let s = sc.filter { $0 >= 0.93 }.count
            let a = sc.isEmpty ? Float(0) : sc.reduce(0, +) / Float(sc.count)
            if s >= 1, h >= (sc.count + 1) / 2, a >= 0.88 {
                return min(maxTake, max(grown, target))
            }
            if grown >= target { break }
        }
        return min(maxTake, max(grown, target))
    }

    /// 把 softJoin 的重叠位置换算成 take，作为截图候选
    private static func estimateTakeBySoftJoin(
        canvas: CGImage,
        next: CGImage,
        chrome: Chrome,
        maxTake: Int,
        matchMaxWidth: Int
    ) -> (take: Int, err: Float)? {
        let scrollH = next.height - chrome.top - chrome.bottom
        guard scrollH > 32,
              let body = crop(next, x: 0, y: chrome.top, width: next.width, height: scrollH)
        else { return nil }
        guard let cG = downscaleGray(canvas, maxWidth: matchMaxWidth),
              let bG = downscaleGray(body, maxWidth: matchMaxWidth)
        else { return nil }
        let cSig = rowProfiles(cG, y0: 0, y1: cG.height, ignoreRightBins: 1)
        let bSig = rowProfiles(bG, y0: 0, y1: bG.height, ignoreRightBins: 1)
        let win = max(10, min(36, cSig.rowCount / 18))
        guard cSig.rowCount > win, bSig.rowCount > win * 2 else { return nil }

        let templStart = cSig.rowCount - win
        let maxSearch = max(0, bSig.rowCount - win)
        var bestScore: Float = -1
        var bestY = 0
        for y in 0...maxSearch {
            let score = profileNCC(
                prev: cSig, prevStart: templStart,
                next: bSig, nextStart: y,
                rows: win
            )
            if score > bestScore {
                bestScore = score
                bestY = y
            }
        }
        guard bestScore >= 0.52 else { return nil }
        let overlapSmall = bestY + win
        let scale = CGFloat(body.height) / CGFloat(bG.height)
        let overlap = Int((CGFloat(overlapSmall) * scale).rounded())
        let take = body.height - overlap
        guard take > 2, take <= maxTake else { return nil }
        return (take, max(0.02, 1 - bestScore))
    }

    /// 误差接近时的 take 选择：截图偏大位移，录屏偏小位移防重复。
    private static func pickTakeCandidate(
        _ candidates: [(take: Int, err: Float)],
        preferLargerTake: Bool
    ) -> (take: Int, err: Float)? {
        guard let minErr = candidates.map(\.err).min() else { return nil }
        // 只在接近全局最优的候选里做大小偏好，避免周期纹理选到远端假峰
        let near = candidates.filter { $0.err <= minErr + 0.004 }
        let pool = near.isEmpty ? candidates : near
        return pool.min(by: {
            if abs($0.err - $1.err) > 0.002 { return $0.err < $1.err }
            if preferLargerTake { return $0.take > $1.take }
            return $0.take < $1.take
        })
    }

    /// 用已拼画布底带在 next 滚动区搜 take，保证接缝对齐的是真实画布底而非上一帧底。
    private static func estimateTakeFromCanvas(
        canvas: CGImage,
        next: CGImage,
        chrome: Chrome,
        maxTake: Int,
        matchMaxWidth: Int,
        preferLargerTake: Bool = false,
        maxError: Float = 0.085,
        canvasGray: GrayImage? = nil,
        nextGray: GrayImage? = nil
    ) -> (take: Int, err: Float)? {
        let nextScrollH = next.height - chrome.top - chrome.bottom
        guard canvas.height > 40, nextScrollH > 40, maxTake > 1 else { return nil }

        let matchW = min(canvas.width, next.width, max(160, matchMaxWidth * 2))
        let cG = canvasGray.flatMap { $0.width == matchW || abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? downscaleGray(canvas, maxWidth: matchW)
        let nG = nextGray.flatMap { $0.width == matchW || abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? downscaleGray(next, maxWidth: matchW)
        guard let cG, let nG else { return nil }

        let nScale = CGFloat(nG.height) / CGFloat(next.height)
        let nTop = Int((CGFloat(chrome.top) * nScale).rounded())
        let nBot = Int((CGFloat(chrome.bottom) * nScale).rounded())
        let nScroll = nG.height - nTop - nBot
        guard cG.height > 24, nScroll > 24 else { return nil }

        let band = min(28, max(14, cG.height / 50))
        let maxTakeS = min(
            nScroll - band - 1,
            max(2, Int((CGFloat(maxTake) * nScale).rounded()))
        )
        guard maxTakeS > 1 else { return nil }

        let usableW = max(8, min(cG.width, nG.width) * 11 / 12)
        guard let cY0 = inkRichBandY(
            in: cG,
            scrollTop: max(0, cG.height / 2),
            scrollBottom: cG.height,
            band: band,
            width: usableW
        ) else { return nil }
        // 模板若高于画布最底，next 中匹配位置要上移同样的 offset
        let offset = cG.height - (cY0 + band)

        var samples: [(take: Int, err: Float)] = []
        var takeS = 0
        while takeS <= maxTakeS {
            let nY0 = nTop + nScroll - takeS - offset - band
            guard nY0 >= nTop else { break }
            let err = rowBandSAD(
                a: cG, ay: cY0,
                b: nG, by: nY0,
                rows: band,
                width: usableW
            )
            samples.append((takeS, err))
            takeS += 2
        }
        guard !samples.isEmpty else { return nil }

        let minErr = samples.map(\.err).min() ?? Float.greatestFiniteMagnitude
        guard minErr < maxError else { return nil }
        let goodLimit = min(maxError, max(minErr * 1.55, minErr + 0.008))
        var candidates: [(take: Int, err: Float)] = []
        for i in 0..<samples.count {
            let err = samples[i].err
            guard err <= goodLimit else { continue }
            let left = i > 0 ? samples[i - 1].err : Float.greatestFiniteMagnitude
            let right = i + 1 < samples.count ? samples[i + 1].err : Float.greatestFiniteMagnitude
            if err <= left && err <= right { candidates.append(samples[i]) }
        }
        if candidates.isEmpty { candidates = samples.filter { $0.err <= goodLimit } }
        guard var best = pickTakeCandidate(candidates, preferLargerTake: preferLargerTake)
        else { return nil }

        let refineLo = max(0, best.take - 3)
        let refineHi = min(maxTakeS, best.take + 3)
        for t in refineLo...refineHi {
            let nY0 = nTop + nScroll - t - offset - band
            guard nY0 >= nTop else { continue }
            let err = rowBandSAD(
                a: cG, ay: cY0,
                b: nG, by: nY0,
                rows: band,
                width: usableW
            )
            let better = err < best.err - 1e-6
                || (abs(err - best.err) <= 1e-6 && (preferLargerTake ? t > best.take : t < best.take))
            if better { best = (t, err) }
        }

        guard best.err < maxError else { return nil }
        let take = Int((CGFloat(best.take) / nScale).rounded())
        return (min(max(0, take), min(maxTake, nextScrollH)), best.err)
    }

    /// 切割线落在笔画上时，吸附到附近更白的行
    private static func snapTakeToWhitespace(
        next: CGImage,
        chrome: Chrome,
        take: Int,
        maxDelta: Int,
        allowShrink: Bool = true,
        nextGray: GrayImage? = nil
    ) -> Int {
        let scrollH = next.height - chrome.top - chrome.bottom
        guard take > 4, take < scrollH, maxDelta > 0 else { return take }
        let matchW = min(next.width, 420)
        let g = nextGray.flatMap { abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? downscaleGray(next, maxWidth: matchW)
        guard let g else { return take }
        let scale = CGFloat(g.height) / CGFloat(next.height)
        let topS = Int((CGFloat(chrome.top) * scale).rounded())
        let botS = Int((CGFloat(chrome.bottom) * scale).rounded())
        let scrollS = g.height - topS - botS
        let takeS = Int((CGFloat(take) * scale).rounded())
        let cutY = topS + scrollS - takeS
        guard cutY > topS + 1, cutY < g.height - botS - 1 else { return take }

        let usableW = max(8, g.width * 11 / 12)
        let white0 = rowMean(g, y: cutY, width: usableW)
        // 朋友圈水印会把「白底」拉到 ~0.88，阈值不能按纯白来
        if white0 > 0.88 { return take }

        let deltaS = max(2, Int((CGFloat(maxDelta) * scale).rounded()))
        var bestY = cutY
        var bestWhite = white0
        let yLo = allowShrink ? max(topS + 1, cutY - deltaS) : max(topS + 1, cutY - deltaS)
        let yHi = allowShrink ? min(g.height - botS - 1, cutY + deltaS) : cutY
        for y in yLo...max(yLo, yHi) {
            let white = rowMean(g, y: y, width: usableW)
            let neigh = (rowMean(g, y: max(topS, y - 1), width: usableW)
                + rowMean(g, y: min(g.height - 1, y + 1), width: usableW)) / 2
            // 真正的行缝：本行和邻行都相对更白
            let gapWhite = min(white, neigh)
            if gapWhite > bestWhite + 0.025 {
                bestWhite = gapWhite
                bestY = y
            }
        }
        guard bestWhite > 0.84, bestWhite > white0 + 0.035 else { return take }
        // bestY 上移 → take 变大；下移 → take 变小（录屏禁用缩小，避免切气泡底）
        if !allowShrink, bestY > cutY { return take }
        let newTakeS = topS + scrollS - bestY
        let newTake = Int((CGFloat(newTakeS) / scale).rounded())
        return min(max(2, newTake), scrollH)
    }

    /// 仅当画布底是「半截字」（底部墨迹带明显短于一行）时，回退到上一空白缝。
    /// 完整一行收尾不裁，避免把正常段尾吃掉。
    private static func trimTrailingPartialLine(_ canvas: CGImage, maxLook: Int) -> CGImage? {
        guard canvas.height > maxLook + 8, maxLook > 8 else { return nil }
        let matchW = min(canvas.width, 420)
        guard let g = downscaleGray(canvas, maxWidth: matchW) else { return nil }
        let scale = CGFloat(g.height) / CGFloat(canvas.height)
        let lookS = max(8, Int((CGFloat(maxLook) * scale).rounded()))
        let usableW = max(8, g.width * 11 / 12)
        let bottom = g.height - 1
        if rowMean(g, y: bottom, width: usableW) > 0.88 { return nil }

        // 从底往上量连续墨迹厚度
        var inkRun = 0
        while inkRun < lookS {
            let y = bottom - inkRun
            if y < 0 { break }
            if 1 - rowMean(g, y: y, width: usableW) < 0.04 { break }
            inkRun += 1
        }
        // 半截字大约 4～40px（1080 宽正文含字脚残段）；完整一行通常更厚
        let inkRunFull = Int((CGFloat(inkRun) / scale).rounded())
        guard inkRunFull >= 4, inkRunFull <= 40 else { return nil }

        // 聊天气泡底是大面积纯色，横向方差极低；误当半截字会切平气泡下缘
        if inkRun >= 3 {
            var varSum: Float = 0
            let sampleRows = min(inkRun, max(3, inkRun / 2))
            for i in 0..<sampleRows {
                let y = bottom - i
                varSum += rowVariance(g, y: y, width: usableW)
            }
            if varSum / Float(sampleRows) < 0.0025 { return nil }
        }

        var gapY: Int?
        let lo = max(0, g.height - lookS)
        for y in stride(from: bottom - inkRun, through: lo, by: -1) {
            let white = rowMean(g, y: y, width: usableW)
            let neigh = y > 0 ? rowMean(g, y: y - 1, width: usableW) : white
            if white > 0.86, neigh > 0.84 {
                gapY = y
                break
            }
        }
        guard let gapY, gapY < g.height - 3 else { return nil }
        let keep = Int((CGFloat(gapY + 1) / scale).rounded())
        guard keep > 16, keep < canvas.height - 2 else { return nil }
        return crop(canvas, x: 0, y: 0, width: canvas.width, height: keep)
    }

    /// 若新片头顶与画布底已重叠，裁掉片头重复行
    private static func trimOverlappingHead(
        canvas: CGImage,
        slice: CGImage,
        maxTrim: Int,
        canvasGray: GrayImage? = nil
    ) -> CGImage? {
        guard canvas.height > 16, slice.height > 16, maxTrim > 4 else { return slice }
        let matchW = min(canvas.width, slice.width, 360)
        let cG = canvasGray.flatMap { abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? downscaleGray(canvas, maxWidth: matchW)
        guard let cG,
              let sG = downscaleGray(slice, maxWidth: matchW)
        else { return slice }

        let scale = CGFloat(sG.height) / CGFloat(slice.height)
        let maxTrimS = min(
            sG.height / 2,
            cG.height / 2,
            max(4, Int((CGFloat(maxTrim) * scale).rounded()))
        )
        let usableW = max(8, min(cG.width, sG.width) * 11 / 12)

        // 片头要有一定墨迹结构，避免纯色/渐变误裁；白/绿泡垫可 trim。
        // 聊天灰缝方差也低，若当垫色 trim 会把气泡间距吃掉叠成「两泡粘连」。
        let headInk = bandInk(sG, y0: 0, rows: min(12, sG.height), width: usableW)
        let headMean = rowMean(sG, y: 0, width: usableW)
        let headVar = rowVariance(sG, y: 0, width: usableW)
        let headIsBubblePad = headVar < 0.0035 && headInk <= 0.025 && !isChatBackgroundMean(headMean, variance: headVar)
        guard headInk > 0.018 || headIsBubblePad else { return slice }

        var bestTrimS = 0
        var bestErr: Float = 1
        // 从大到小找最长的高置信重叠（录屏正文行重复时需要更大 trim + 略松阈值）
        var trimS = maxTrimS
        let minTrimS = max(6, maxTrimS / 6)
        while trimS >= minTrimS {
            let cY0 = cG.height - trimS
            let err = rowBandSAD(
                a: cG, ay: cY0,
                b: sG, by: 0,
                rows: trimS,
                width: usableW
            )
            let ncc = rowBandNCC(
                a: cG, ay: cY0,
                b: sG, by: 0,
                rows: trimS,
                width: usableW
            )
            let good = (err < 0.038 && err < bestErr) || (ncc >= 0.86 && err < bestErr + 0.015)
            if good {
                bestErr = min(bestErr, err)
                bestTrimS = trimS
                break
            }
            trimS -= 2
        }
        guard bestTrimS > 0 else { return slice }
        let trim = Int((CGFloat(bestTrimS) / scale).rounded())
        guard trim > 2, trim < slice.height - 2 else { return slice }
        return crop(slice, x: 0, y: trim, width: slice.width, height: slice.height - trim)
    }

    /// 用上一帧滚动区底带在 next 里搜 take：比中部多锚点投票更抗「相似行」假高峰。
    private static func estimateTakeByBottomBand(
        previous: CGImage,
        next: CGImage,
        chrome: Chrome,
        maxTake: Int,
        matchMaxWidth: Int,
        preferAround: Int? = nil,
        /// 全分辨率邻域半径；nil 时沿用旧公式（截图偏大 / 录屏 maxTakeS/8）
        aroundRadius: Int? = nil,
        maxError: Float = 0.085,
        preferLargerTake: Bool = false,
        previousGray: GrayImage? = nil,
        nextGray: GrayImage? = nil
    ) -> (take: Int, err: Float)? {
        let scrollH = previous.height - chrome.top - chrome.bottom
        let nextScrollH = next.height - chrome.top - chrome.bottom
        guard scrollH > 40, nextScrollH > 40, maxTake > 1 else { return nil }

        let matchW = min(previous.width, next.width, max(160, matchMaxWidth * 2))
        let pG = previousGray.flatMap { abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? downscaleGray(previous, maxWidth: matchW)
        let nG = nextGray.flatMap { abs($0.width - matchW) <= 8 ? $0 : nil }
            ?? downscaleGray(next, maxWidth: matchW)
        guard let pG, let nG else { return nil }

        let pScale = CGFloat(pG.height) / CGFloat(previous.height)
        let nScale = CGFloat(nG.height) / CGFloat(next.height)
        let pTop = Int((CGFloat(chrome.top) * pScale).rounded())
        let pBot = Int((CGFloat(chrome.bottom) * pScale).rounded())
        let nTop = Int((CGFloat(chrome.top) * nScale).rounded())
        let nBot = Int((CGFloat(chrome.bottom) * nScale).rounded())
        let pScroll = pG.height - pTop - pBot
        let nScroll = nG.height - nTop - nBot
        guard pScroll > 24, nScroll > 24 else { return nil }

        let band = min(28, max(14, pScroll / 40))
        let maxTakeS = min(
            nScroll - band - 1,
            max(2, Int((CGFloat(maxTake) * nScale).rounded()))
        )
        guard maxTakeS > 1 else { return nil }

        let usableW = max(8, min(pG.width, nG.width) * 11 / 12)
        // 正文页底常是留白，SAD 会在大位移处假匹配；改选靠近底部的「有墨迹」带
        guard let pY0 = inkRichBandY(
            in: pG,
            scrollTop: pTop,
            scrollBottom: pG.height - pBot,
            band: band,
            width: usableW
        ) else { return nil }

        // 若有投票提示，先在其邻域搜；否则全范围（粗步长再精修）
        let centerS = preferAround.map { Int((CGFloat($0) * nScale).rounded()) }
        let searchLo: Int
        let searchHi: Int
        if let c = centerS {
            let radius: Int
            if let aroundRadius {
                radius = max(24, Int((CGFloat(aroundRadius) * nScale).rounded()))
            } else if preferLargerTake {
                radius = max(36, maxTakeS / 4)
            } else {
                radius = max(24, maxTakeS / 8)
            }
            searchLo = max(0, c - radius)
            searchHi = min(maxTakeS, c + radius)
        } else {
            searchLo = 0
            searchHi = maxTakeS
        }

        var samples: [(take: Int, err: Float)] = []
        samples.reserveCapacity(max(8, (searchHi - searchLo) / 2 + 1))
        var takeS = searchLo
        while takeS <= searchHi {
            let nY0 = nTop + nScroll - takeS - band
            guard nY0 >= nTop else { break }
            let err = rowBandSAD(
                a: pG, ay: pY0,
                b: nG, by: nY0,
                rows: band,
                width: usableW
            )
            samples.append((takeS, err))
            takeS += 2
        }
        guard !samples.isEmpty else { return nil }

        // 在足够好的局部最小里取最小 take，避免全局最小落在远处相似行
        let minErr = samples.map(\.err).min() ?? Float.greatestFiniteMagnitude
        guard minErr < maxError else { return nil }
        let goodLimit = min(maxError, max(minErr * 1.55, minErr + 0.008))

        var candidates: [(take: Int, err: Float)] = []
        for i in 0..<samples.count {
            let err = samples[i].err
            guard err <= goodLimit else { continue }
            let left = i > 0 ? samples[i - 1].err : Float.greatestFiniteMagnitude
            let right = i + 1 < samples.count ? samples[i + 1].err : Float.greatestFiniteMagnitude
            if err <= left && err <= right {
                candidates.append(samples[i])
            }
        }
        // 无局部最小时退回阈值内最小 take
        if candidates.isEmpty {
            candidates = samples.filter { $0.err <= goodLimit }
        }
        guard var best = pickTakeCandidate(candidates, preferLargerTake: preferLargerTake)
        else { return nil }

        // 邻域精修
        let refineLo = max(searchLo, best.take - 3)
        let refineHi = min(searchHi, best.take + 3)
        if refineLo <= refineHi {
            for t in refineLo...refineHi {
                let nY0 = nTop + nScroll - t - band
                guard nY0 >= nTop else { continue }
                let err = rowBandSAD(
                    a: pG, ay: pY0,
                    b: nG, by: nY0,
                    rows: band,
                    width: usableW
                )
                let better = err < best.err - 1e-6
                    || (abs(err - best.err) <= 1e-6 && (preferLargerTake ? t > best.take : t < best.take))
                if better { best = (t, err) }
            }
        }

        guard best.err < maxError else { return nil }
        let take = Int((CGFloat(best.take) / nScale).rounded())
        return (min(max(0, take), min(maxTake, nextScrollH)), best.err)
    }

    /// 从滚动区底部往上找一条墨迹足够的带，避开大段留白假匹配
    private static func inkRichBandY(
        in g: GrayImage,
        scrollTop: Int,
        scrollBottom: Int,
        band: Int,
        width: Int
    ) -> Int? {
        let lo = scrollTop
        let hi = scrollBottom
        guard hi - lo > band + 4 else { return nil }
        let minY = lo + (hi - lo) / 3
        var y = hi - band
        var bestY = y
        var bestInk: Float = -1
        while y >= minY {
            let ink = bandInk(g, y0: y, rows: band, width: width)
            if ink > bestInk {
                bestInk = ink
                bestY = y
            }
            // 墨迹够用就停在更靠下的位置
            if ink >= 0.045 { return y }
            y -= max(2, band / 3)
        }
        guard bestInk >= 0.02 else { return nil }
        return bestY
    }

    private static func bandInk(_ g: GrayImage, y0: Int, rows: Int, width: Int) -> Float {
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

    private static func softJoinScroll(
        canvas: CGImage,
        next: CGImage,
        chrome: Chrome,
        options: StitchOptions,
        maxNewRatio: CGFloat = 0.22,
        minScore: Float = 0.70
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
        // 截图大位移时重叠可能只在上部，搜索放到滚动区大部分
        let maxSearch = min(
            max(bSig.rowCount - win, 0),
            Int(CGFloat(bSig.rowCount) * (1 - maxNewRatio * 0.35))
        )
        var bestScore: Float = -1
        var bestY = 0
        for y in 0...max(0, maxSearch) {
            let score = profileNCC(prev: cSig, prevStart: templStart, next: bSig, nextStart: y, rows: win)
            if score > bestScore {
                bestScore = score
                bestY = y
            }
        }
        // 必须够置信且新增不超过上限，禁止「失败就整页硬贴」
        guard bestScore >= minScore else { return nil }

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
        // 先按滚动重叠自动重排，再整段拼接（避免相册多选乱序）
        progress?(0.14)
        let ordered = orderScreenshotFrames(frames, chrome: chrome, options: options)
        progress?(0.18)
        let combined = try stitchScrollContent(
            ordered,
            chrome: chrome,
            options: options,
            forceJoin: true,
            progress: progress
        )
        progress?(1.0)
        return StitchResult(
            image: combined,
            segments: [combined],
            meta: StitchMeta(
                inputCount: frames.count,
                segmentCount: 1,
                outputWidth: combined.width,
                outputHeight: combined.height,
                fromVideo: false
            )
        )
    }

    /// 按「上帧底 ↔ 下帧顶」重叠把截图排成自上而下的阅读顺序；置信不足则保持原序。
    private static func orderScreenshotFrames(
        _ frames: [CGImage],
        chrome: Chrome,
        options: StitchOptions
    ) -> [CGImage] {
        let n = frames.count
        guard n >= 2 else { return frames }

        let matchW = min(frames[0].width, options.matchMaxWidth)
        var sigs: [RowProfile] = []
        sigs.reserveCapacity(n)
        for frame in frames {
            guard let g = downscaleGray(frame, maxWidth: matchW) else { return frames }
            let scale = CGFloat(g.height) / CGFloat(frame.height)
            let topS = Int((CGFloat(chrome.top) * scale).rounded())
            let botS = Int((CGFloat(chrome.bottom) * scale).rounded())
            sigs.append(rowProfiles(g, y0: topS, y1: g.height - botS, ignoreRightBins: 1))
        }

        // weight[i][j]：i 在上、j 在下的边权；无可靠重叠为 0
        var weight = [[Float]](repeating: [Float](repeating: 0, count: n), count: n)
        var edgeCount = 0
        for i in 0..<n {
            for j in 0..<n where i != j {
                if let link = matchScrollLink(
                    prev: sigs[i],
                    next: sigs[j],
                    maxRatio: options.maxOverlapRatio,
                    minScore: 0.55,
                    includeBottomAnchors: true
                ), link.dy > 2 {
                    weight[i][j] = link.score
                    edgeCount += 1
                }
            }
        }
        guard edgeCount >= n - 1 else { return frames }

        let originalPath = Array(0..<n)
        let originalScore = pathScore(originalPath, weight: weight)

        let bestPath: [Int]
        if n <= 8 {
            bestPath = bestHamiltonPathDP(n: n, weight: weight) ?? originalPath
        } else {
            bestPath = bestHamiltonPathGreedy(n: n, weight: weight) ?? originalPath
        }

        let bestScore = pathScore(bestPath, weight: weight)
        let bestEdges = validEdgeCount(bestPath, weight: weight)
        // 不优于原序，或路径上有效边不够，避免乱排
        guard bestEdges >= n - 1, bestScore > originalScore + 0.05 else { return frames }

        return bestPath.map { frames[$0] }
    }

    private static func pathScore(_ path: [Int], weight: [[Float]]) -> Float {
        guard path.count >= 2 else { return 0 }
        var sum: Float = 0
        for k in 0..<(path.count - 1) {
            sum += weight[path[k]][path[k + 1]]
        }
        return sum
    }

    private static func validEdgeCount(_ path: [Int], weight: [[Float]]) -> Int {
        guard path.count >= 2 else { return 0 }
        var c = 0
        for k in 0..<(path.count - 1) {
            if weight[path[k]][path[k + 1]] > 0 { c += 1 }
        }
        return c
    }

    /// 最大权 Hamilton 路径（恰好访问每个节点一次），N≤8
    private static func bestHamiltonPathDP(n: Int, weight: [[Float]]) -> [Int]? {
        let full = 1 << n
        // dp[mask][end] = 最佳分数；prevNode[mask][end] = 前驱
        var dp = [[Float]](repeating: [Float](repeating: -Float.greatestFiniteMagnitude, count: n), count: full)
        var prevNode = [[Int]](repeating: [Int](repeating: -1, count: n), count: full)
        for i in 0..<n {
            dp[1 << i][i] = 0
        }
        for mask in 0..<full {
            for end in 0..<n where (mask & (1 << end)) != 0 {
                let cur = dp[mask][end]
                guard cur > -Float.greatestFiniteMagnitude / 2 else { continue }
                for nxt in 0..<n where (mask & (1 << nxt)) == 0 {
                    let w = weight[end][nxt]
                    let cand = cur + w
                    let nmask = mask | (1 << nxt)
                    if cand > dp[nmask][nxt] {
                        dp[nmask][nxt] = cand
                        prevNode[nmask][nxt] = end
                    }
                }
            }
        }
        let all = full - 1
        var bestEnd = 0
        var bestVal = dp[all][0]
        for end in 1..<n where dp[all][end] > bestVal {
            bestVal = dp[all][end]
            bestEnd = end
        }
        guard bestVal > -Float.greatestFiniteMagnitude / 2 else { return nil }

        var pathRev: [Int] = []
        var mask = all
        var cur = bestEnd
        while cur >= 0 {
            pathRev.append(cur)
            let p = prevNode[mask][cur]
            if p < 0 { break }
            mask ^= (1 << cur)
            cur = p
        }
        return pathRev.reversed()
    }

    /// N>8：从入边最弱的若干起点贪心延长
    private static func bestHamiltonPathGreedy(n: Int, weight: [[Float]]) -> [Int]? {
        var inSum = [Float](repeating: 0, count: n)
        for i in 0..<n {
            for j in 0..<n where i != j {
                inSum[j] += weight[i][j]
            }
        }
        let starts = (0..<n).sorted { inSum[$0] < inSum[$1] }.prefix(min(6, n))
        var bestPath: [Int]?
        var bestScore: Float = -Float.greatestFiniteMagnitude
        for start in starts {
            var used = [Bool](repeating: false, count: n)
            var path = [start]
            used[start] = true
            while path.count < n {
                let last = path[path.count - 1]
                var pick = -1
                var pickW: Float = -1
                for j in 0..<n where !used[j] {
                    let w = weight[last][j]
                    if w > pickW {
                        pickW = w
                        pick = j
                    }
                }
                if pick < 0 { break }
                // 无正权边时仍接上，保证路径完整；分数会偏低并触发回退
                used[pick] = true
                path.append(pick)
            }
            guard path.count == n else { continue }
            let score = pathScore(path, weight: weight)
            if score > bestScore {
                bestScore = score
                bestPath = path
            }
        }
        return bestPath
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
        let count = w * h
        let ptr = data.bindMemory(to: UInt8.self, capacity: count)
        var pixels = [Float](repeating: 0, count: count)
        // UInt8→Float /255：vDSP 比逐像素循环快一个数量级
        pixels.withUnsafeMutableBufferPointer { out in
            vDSP_vfltu8(ptr, 1, out.baseAddress!, 1, vDSP_Length(count))
        }
        var scale: Float = 1.0 / 255.0
        pixels.withUnsafeMutableBufferPointer { out in
            vDSP_vsmul(out.baseAddress!, 1, &scale, out.baseAddress!, 1, vDSP_Length(count))
        }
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
        roughTake: Int,
        preferLargerTake: Bool = false,
        previousGray: GrayImage? = nil,
        nextGray: GrayImage? = nil
    ) -> Int {
        let scrollH = previous.height - chrome.top - chrome.bottom
        let nextScrollH = next.height - chrome.top - chrome.bottom
        guard roughTake > 4, scrollH > 16, nextScrollH > 16 else { return roughTake }

        let band = min(24, max(12, scrollH / 50))
        // 优先复用调用方缓存灰度（录屏可用 bandMatchW）；否则全宽精修
        let pG: GrayImage
        let nG: GrayImage
        if let pg = previousGray, let ng = nextGray, abs(pg.width - ng.width) <= 8 {
            pG = pg
            nG = ng
        } else {
            let matchW = min(previous.width, next.width)
            guard let a = downscaleGray(previous, maxWidth: matchW),
                  let b = downscaleGray(next, maxWidth: matchW)
            else { return roughTake }
            pG = a
            nG = b
        }

        let nScale = CGFloat(nG.height) / CGFloat(next.height)
        let bandS = max(8, Int((CGFloat(band) * nScale).rounded()))
        let topS = Int((CGFloat(chrome.top) * nScale).rounded())
        let botS = Int((CGFloat(chrome.bottom) * nScale).rounded())
        let scrollS = nG.height - topS - botS
        let roughS = Int((CGFloat(roughTake) * nScale).rounded())
        // 截图窗口放宽，避免精修困在偏小假峰里
        let window = preferLargerTake
            ? max(28, Int((56 * nScale).rounded()) + 4)
            : max(16, Int((28 * nScale).rounded()) + 2)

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

            // 截图：误差接近时偏大 take；录屏：偏小防重复
            let sizeBetter = preferLargerTake ? takeS > bestTakeS : takeS < bestTakeS
            let better = err < bestErr - 0.0004
                || (abs(err - bestErr) <= 0.0004 && sizeBetter)
                || (abs(err - bestErr) <= 0.0004 && takeS == bestTakeS && gap > bestGapScore + 0.01)
            if better {
                bestErr = err
                bestTakeS = takeS
                bestGapScore = gap
            }
        }

        // 在误差不恶化的前提下吸附到更白切割行
        var snapped = bestTakeS
        var snapGap = bestGapScore
        let snapRange = preferLargerTake ? (-4...8) : (-4...3)
        for delta in snapRange {
            let takeS = bestTakeS + delta
            guard takeS >= lo, takeS <= hi else { continue }
            if !preferLargerTake, takeS > roughS + 3 { continue }
            let nY0 = topS + scrollS - takeS - bandS
            guard nY0 >= topS, nY0 + bandS <= nG.height - botS else { continue }
            let err = rowBandSAD(
                a: pG, ay: pY0,
                b: nG, by: nY0,
                rows: bandS,
                width: min(usableW, nG.width)
            )
            guard err <= bestErr * 1.06 else { continue }
            let cutY = topS + scrollS - takeS
            let gap = rowMean(nG, y: cutY, width: usableW)
            let sizeTie = preferLargerTake ? takeS > snapped : takeS < snapped
            if gap > snapGap + 0.008 || (abs(gap - snapGap) <= 0.008 && sizeTie) {
                snapGap = gap
                snapped = takeS
            }
        }

        let refined = Int((CGFloat(snapped) / nScale).rounded())
        return min(max(2, refined), nextScrollH)
    }

    private static func rowBandNCC(
        a: GrayImage, ay: Int,
        b: GrayImage, by: Int,
        rows: Int,
        width: Int
    ) -> Float {
        let w = min(width, a.width, b.width)
        guard rows > 0, w > 0, ay >= 0, by >= 0,
              ay + rows <= a.height, by + rows <= b.height else { return -1 }
        let step = w > 400 ? 2 : 1
        var count = 0
        var sumA: Float = 0
        var sumB: Float = 0
        var x = 0
        while x < w {
            for r in 0..<rows {
                sumA += a.pixels[(ay + r) * a.width + x]
                sumB += b.pixels[(by + r) * b.width + x]
                count += 1
            }
            x += step
        }
        guard count > 0 else { return -1 }
        let meanA = sumA / Float(count)
        let meanB = sumB / Float(count)
        var num: Float = 0
        var denA: Float = 0
        var denB: Float = 0
        x = 0
        while x < w {
            for r in 0..<rows {
                let da = a.pixels[(ay + r) * a.width + x] - meanA
                let db = b.pixels[(by + r) * b.width + x] - meanB
                num += da * db
                denA += da * da
                denB += db * db
            }
            x += step
        }
        let den = sqrt(denA * denB)
        guard den > 1e-6 else { return 0 }
        return max(-1, min(1, num / den))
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
        rowMeanRange(g, y: y, x0: 0, x1: min(width, g.width))
    }

    private static func rowMeanRange(_ g: GrayImage, y: Int, x0: Int, x1: Int) -> Float {
        let base = y * g.width
        let lo = max(0, x0)
        let hi = min(g.width, max(lo + 1, x1))
        var sum: Float = 0
        var count = 0
        var x = lo
        while x < hi {
            sum += g.pixels[base + x]
            x += 2
            count += 1
        }
        return sum / Float(max(count, 1))
    }

    /// 行内亮度方差：正文墨迹高，聊天气泡纯色底接近 0
    private static func rowVariance(_ g: GrayImage, y: Int, width: Int) -> Float {
        rowVarianceRange(g, y: y, x0: 0, x1: min(width, g.width))
    }

    private static func rowVarianceRange(_ g: GrayImage, y: Int, x0: Int, x1: Int) -> Float {
        let base = y * g.width
        let lo = max(0, x0)
        let hi = min(g.width, max(lo + 1, x1))
        var sum: Float = 0
        var sumSq: Float = 0
        var count = 0
        var x = lo
        while x < hi {
            let v = g.pixels[base + x]
            sum += v
            sumSq += v * v
            x += 2
            count += 1
        }
        let n = Float(max(count, 1))
        let mean = sum / n
        return max(0, sumSq / n - mean * mean)
    }

    /// 画布底带与待贴顶带是否真对齐；不对齐时不应做保墨融合
    private static func seamOverlapMatches(top: CGImage, bottom: CGImage, blend: Int) -> Bool {
        let b = max(1, blend)
        guard top.height > b, bottom.height > b else { return false }
        let matchW = min(top.width, bottom.width, 360)
        guard let tG = downscaleGray(top, maxWidth: matchW),
              let bG = downscaleGray(bottom, maxWidth: matchW)
        else { return false }
        let band = max(1, Int((CGFloat(b) * CGFloat(tG.height) / CGFloat(top.height)).rounded()))
        guard tG.height > band, bG.height > band else { return false }
        let err = rowBandSAD(
            a: tG, ay: tG.height - band,
            b: bG, by: 0,
            rows: band,
            width: min(tG.width, bG.width) * 11 / 12
        )
        return err < 0.045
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
