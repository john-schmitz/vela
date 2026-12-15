// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "Vela",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "VelaCore", targets: ["VelaCore"]),
    ],
    targets: [
        .target(name: "VelaCore"),
        .testTarget(name: "VelaCoreTests", dependencies: ["VelaCore"]),
    ],
    swiftLanguageModes: [.v5]
)
