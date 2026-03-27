// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KeywordBlockerCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "KeywordBlockerCore",
            targets: ["KeywordBlockerCore"]
        ),
    ],
    targets: [
        .target(
            name: "KeywordBlockerCore",
            path: "KeywordBlockerShared"
        ),
        .testTarget(
            name: "KeywordBlockerCoreTests",
            dependencies: ["KeywordBlockerCore"],
            path: "KeywordBlockerCoreTests"
        ),
    ]
)
