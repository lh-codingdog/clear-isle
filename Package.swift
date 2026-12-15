// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClearIsle",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "ClearIsle", targets: ["ClearIsle"])],
    targets: [
        .target(name: "IsleCore"),
        .executableTarget(name: "ClearIsle", dependencies: ["IsleCore"]),
        .testTarget(name: "IsleCoreTests", dependencies: ["IsleCore"]),
    ]
)
