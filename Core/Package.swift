// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "VBTCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "VBTCore", targets: ["VBTCore"])],
    targets: [
        .target(name: "VBTCore"),
        .testTarget(name: "VBTCoreTests", dependencies: ["VBTCore"]),
    ]
)
