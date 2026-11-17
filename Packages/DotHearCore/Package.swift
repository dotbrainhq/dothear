// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DotHearCore",
    platforms: [.macOS("14.4")],
    products: [.library(name: "DotHearCore", targets: ["DotHearCore"])],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", from: "0.18.3")
    ],
    targets: [
        .target(
            name: "DotHearCore",
            dependencies: [.product(name: "FluidAudio", package: "FluidAudio")]),
        .testTarget(
            name: "DotHearCoreTests",
            dependencies: ["DotHearCore"],
            resources: [.copy("Fixtures")]),
    ]
)
