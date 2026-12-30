// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "QuotaBar",
    defaultLocalization: "pt-BR",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "QuotaBar", targets: ["QuotaBar"]),
        .library(name: "QuotaBarCore", targets: ["QuotaBarCore"])
    ],
    targets: [
        .target(
            name: "QuotaBarCore",
            path: "Sources/QuotaBarCore"
        ),
        .executableTarget(
            name: "QuotaBar",
            dependencies: ["QuotaBarCore"],
            path: "Sources/QuotaBar"
        ),
        .testTarget(
            name: "QuotaBarCoreTests",
            dependencies: ["QuotaBarCore"],
            path: "Tests/QuotaBarCoreTests"
        )
    ]
)
