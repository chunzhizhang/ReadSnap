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
    ]
)
