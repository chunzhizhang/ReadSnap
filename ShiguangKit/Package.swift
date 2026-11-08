// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ShiguangKit",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "ShiguangKit", targets: ["ShiguangKit"])
    ],
    targets: [
        .target(
            name: "ShiguangKit",
            path: "Sources"
        )
    ]
)
