// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "Vela",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "VelaCore", targets: ["VelaCore"]),
        .executable(name: "Vela", targets: ["VelaApp"]),
    ],
    targets: [
        .target(name: "VelaCore"),
        .executableTarget(name: "VelaApp", dependencies: ["VelaCore"]),
        .testTarget(name: "VelaCoreTests", dependencies: ["VelaCore"]),
        .testTarget(name: "VelaAppTests", dependencies: ["VelaApp"]),
    ],
    swiftLanguageModes: [.v5]
)
