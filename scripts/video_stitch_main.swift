import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// CLI: video_stitch <input.mp4> <output.png>
@main
enum Main {
    static func main() async {
        let args = CommandLine.arguments
        guard args.count >= 3 else {
            fputs("usage: video_stitch <input.mp4> <output.png>\n", stderr)
            exit(64)
        }
        let url = URL(fileURLWithPath: args[1])
        let out = URL(fileURLWithPath: args[2])
        let t0 = CFAbsoluteTimeGetCurrent()
        do {
            let frames = try await VideoFrameExtractor.frames(from: url) { _ in }
            guard let first = frames.first else {
                fputs("error: no frames\n", stderr)
                exit(2)
            }
            let t1 = CFAbsoluteTimeGetCurrent()
            fputs(
                String(
                    format: "extract %.2fs frames=%d size=%dx%d\n",
                    t1 - t0,
                    frames.count,
                    first.width,
                    first.height
                ),
                stderr
            )
            let result = try await StitchEngine.stitch(images: frames, fromVideo: true) { _ in }
            let t2 = CFAbsoluteTimeGetCurrent()
            let scene = result.meta.videoScene?.rawValue ?? "nil"
            fputs(
                String(
                    format: "stitch %.2fs scene=%@ out=%dx%d total=%.2fs\n",
                    t2 - t1,
                    scene as NSString,
                    result.image.width,
                    result.image.height,
                    t2 - t0
                ),
                stderr
            )
            guard let dest = CGImageDestinationCreateWithURL(
                out as CFURL,
                UTType.png.identifier as CFString,
                1,
                nil
            ) else {
                fputs("error: cannot write \(out.path)\n", stderr)
                exit(2)
            }
            CGImageDestinationAddImage(dest, result.image, nil)
            CGImageDestinationFinalize(dest)
            fputs("out=\(out.path)\n", stderr)
        } catch {
            fputs("error: \(error)\n", stderr)
            exit(2)
        }
    }
}
