// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ShogiCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "ShogiCore", targets: ["ShogiCore"])],
    targets: [
        // The search is far too slow unoptimised, so Debug builds use -O here too.
        .target(name: "ShogiCore", swiftSettings: [.unsafeFlags(["-O"], .when(configuration: .debug))]),
        .testTarget(name: "ShogiCoreTests", dependencies: ["ShogiCore"]),
    ]
)
