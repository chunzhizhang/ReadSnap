import CoreGraphics
import XCTest
@testable import ReadSnapStitch

final class StitchEngineTests: XCTestCase {
    func testChromeAwareStitchGrowsByScrollDelta() async throws {
        let w = 240
        let h = 480
        let top = 40
        let bottom = 30
        // 固定顶/底栏 + 可滚动中区
        let f0 = Self.makeChromeScreen(width: w, viewH: h, top: top, bottom: bottom, offsetY: 0)
        let f1 = Self.makeChromeScreen(width: w, viewH: h, top: top, bottom: bottom, offsetY: 120)
        let f2 = Self.makeChromeScreen(width: w, viewH: h, top: top, bottom: bottom, offsetY: 260)

        let result = try await StitchEngine.stitch(images: [f0, f1, f2], fromVideo: true)
        // 顶栏 + 首屏滚动区 + 追加 260 + 底栏 ≈ top + (h-top-bottom) + 260 + bottom = h + 260
        XCTAssertLessThanOrEqual(abs(result.image.height - (h + 260)), 4)
    }

    func testPairwiseExactDy() async throws {
        let w = 240
        let h = 480
        let a = Self.makeChromeScreen(width: w, viewH: h, top: 36, bottom: 28, offsetY: 0)
        let b = Self.makeChromeScreen(width: w, viewH: h, top: 36, bottom: 28, offsetY: 90)
        let result = try await StitchEngine.stitch(images: [a, b], fromVideo: true)
        XCTAssertLessThanOrEqual(abs(result.image.height - (h + 90)), 4)
    }

    /// 截图路径：临界大位移应整段拼接，且高度接近真实滚动量
    func testScreenshotPathStaysSingleSegmentWithLargeScroll() async throws {
        let w = 240
        let h = 480
        let top = 40
        let bottom = 30
        let scroll = h - top - bottom
        // 旧逻辑相邻 maxRatio=0.38 临界；外层 match 断链会拆成多段
        let step = Int(CGFloat(scroll) * 0.38)
        let frames = (0..<3).map { i in
            Self.makeChromeScreen(width: w, viewH: h, top: top, bottom: bottom, offsetY: i * step)
        }

        let result = try await StitchEngine.stitch(images: frames, fromVideo: false)
        XCTAssertEqual(result.meta.segmentCount, 1)
        XCTAssertEqual(result.segments.count, 1)
        XCTAssertGreaterThan(result.image.height, h)
    }

    /// 更大位移时仍不得拆段（高度允许一定误差）
    func testScreenshotPathNeverSplitsOnHarderScroll() async throws {
        let w = 240
        let h = 480
        let top = 40
        let bottom = 30
        let scroll = h - top - bottom
        let step = Int(CGFloat(scroll) * 0.55)
        let frames = (0..<6).map { i in
            Self.makeChromeScreen(width: w, viewH: h, top: top, bottom: bottom, offsetY: i * step)
        }
        let result = try await StitchEngine.stitch(images: frames, fromVideo: false)
        XCTAssertEqual(result.meta.segmentCount, 1)
        XCTAssertGreaterThan(result.image.height, h + step)
    }

    /// 乱序截图应自动排成滚动顺序，高度接近正序结果
    func testScreenshotAutoOrdersShuffledFrames() async throws {
        let w = 240
        let h = 480
        let top = 40
        let bottom = 30
        let scroll = h - top - bottom
        let step = Int(CGFloat(scroll) * 0.42)
        let ordered = (0..<5).map { i in
            Self.makeChromeScreen(width: w, viewH: h, top: top, bottom: bottom, offsetY: i * step)
        }
        let shuffled = [ordered[3], ordered[0], ordered[4], ordered[1], ordered[2]]

        let expected = try await StitchEngine.stitch(images: ordered, fromVideo: false)
        let result = try await StitchEngine.stitch(images: shuffled, fromVideo: false)
        XCTAssertEqual(result.meta.segmentCount, 1)
        XCTAssertLessThanOrEqual(abs(result.image.height - expected.image.height), 24)
        XCTAssertGreaterThan(result.image.height, h + 2 * step)
    }

    /// 顶/底固定色带 + 中间滚动纹理
    private static func makeChromeScreen(
        width: Int,
        viewH: Int,
        top: Int,
        bottom: Int,
        offsetY: Int
    ) -> CGImage {
        let ctx = CGContext(
            data: nil,
            width: width,
            height: viewH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        for visualY in 0..<viewH {
            let quartzY = viewH - 1 - visualY
            if visualY < top {
                ctx.setFillColor(CGColor(red: 0.12, green: 0.12, blue: 0.14, alpha: 1))
            } else if visualY >= viewH - bottom {
                ctx.setFillColor(CGColor(red: 0.95, green: 0.95, blue: 0.97, alpha: 1))
            } else {
                let contentY = offsetY + (visualY - top)
                let band = (contentY / 20) % 5
                let colors: [(CGFloat, CGFloat, CGFloat)] = [
                    (0.92, 0.25, 0.22),
                    (0.22, 0.78, 0.35),
                    (0.22, 0.35, 0.9),
                    (0.95, 0.82, 0.2),
                    (0.62, 0.25, 0.82)
                ]
                let c = colors[band]
                ctx.setFillColor(CGColor(red: c.0, green: c.1, blue: c.2, alpha: 1))
            }
            ctx.fill(CGRect(x: 0, y: quartzY, width: width, height: 1))
            if visualY >= top, visualY < viewH - bottom {
                let contentY = offsetY + (visualY - top)
                let xMark = (contentY * 17) % max(1, width - 24)
                ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
                ctx.fill(CGRect(x: 12 + xMark, y: quartzY, width: 5, height: 1))
            }
        }
        return ctx.makeImage()!
    }
}
