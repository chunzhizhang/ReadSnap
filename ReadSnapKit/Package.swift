// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ReadSnapKit",
    platforms: [.iOS(.v17)],
    products: [
        /// 主 App：模型 / OCR / 持久化 / Inbox 消费
        .library(name: "ReadSnapKit", targets: ["ReadSnapKit"]),
        /// Share Extension：仅 App Group 中转，不链 SwiftData / Vision
        .library(name: "ReadSnapShareSupport", targets: ["ReadSnapShareSupport"]),
        /// 拼长图引擎（主 App 视频/截图；Broadcast 边录边拼共用 LiveStitchSession）
        .library(name: "ReadSnapStitch", targets: ["ReadSnapStitch"]),
    ],
    targets: [
        .target(
            name: "ReadSnapShareSupport",
            path: "Sources/ReadSnapShareSupport"
        ),
        .target(
            name: "ReadSnapKit",
            dependencies: ["ReadSnapShareSupport"],
            path: "Sources/ReadSnapKit"
        ),
        .target(
            name: "ReadSnapStitch",
            path: "Sources/ReadSnapStitch"
        ),
        .testTarget(
            name: "ReadSnapStitchTests",
            dependencies: ["ReadSnapStitch"],
            path: "Tests/ReadSnapStitchTests"
        ),
    ]
)
