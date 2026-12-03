import CoreGraphics
import Foundation
import ImageIO
import XCTest
@testable import ReadSnapStitch

final class GuxiangFixtureTests: XCTestCase {
    func testGuxiangThreeShotsKeepsMiddleContentHeight() async throws {
        let frames = try Self.loadFixtures()
        XCTAssertEqual(frames.count, 3)

        let result = try await StitchEngine.stitch(images: frames, fromVideo: false)
        // 三张 1024 高截图：修复前 ~2169 且丢掉「第二日/宏儿」段；修复后应更高
        let h0 = frames[0].height
        XCTAssertEqual(result.meta.segmentCount, 1)
        XCTAssertGreaterThan(
            result.image.height,
            Int(Double(h0) * 2.3),
            "stitched height \(result.image.height) too short vs frame \(h0); likely dropped middle content"
        )

        if let url = Self.outURL() {
            Self.writePNG(result.image, to: url)
        }
    }

    private static func loadFixtures() throws -> [CGImage] {
        let roots = [
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent() // Tests/ReadSnapStitchTests
                .deletingLastPathComponent() // Tests
                .deletingLastPathComponent() // ReadSnapKit
                .deletingLastPathComponent() // repo
                .appendingPathComponent("Fixtures/guxiang"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Fixtures/guxiang"),
        ]
        let names = ["01.png", "02.png", "03.png"]
        for root in roots {
            let imgs = names.compactMap { name -> CGImage? in
                let url = root.appendingPathComponent(name)
                guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                return CGImageSourceCreateImageAtIndex(src, 0, nil)
            }
            if imgs.count == 3 { return imgs }
        }
        throw XCTSkip("Fixtures/guxiang not found from \(FileManager.default.currentDirectoryPath)")
    }

    private static func outURL() -> URL? {
        let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Fixtures/guxiang", isDirectory: true)
        guard FileManager.default.fileExists(atPath: dir.path) else { return nil }
        return dir.appendingPathComponent("stitched_diag.png")
    }

    private static func writePNG(_ image: CGImage, to url: URL) {
        guard let dest = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else { return }
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
    }
}
