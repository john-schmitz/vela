// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "Vela",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "VelaCore", targets: ["VelaCore"]),
        .library(name: "VelaLauncherUI", targets: ["VelaLauncherUI"]),
        .executable(name: "Vela", targets: ["VelaApp"]),
        .executable(name: "VelaDesigner", targets: ["VelaDesigner"]),
        .executable(name: "VelaProfiler", targets: ["VelaProfiler"]),
    ],
    targets: [
        .target(name: "VelaCore"),
        .target(name: "VelaLauncherUI", dependencies: ["VelaCore"]),
        .executableTarget(name: "VelaApp", dependencies: ["VelaCore", "VelaLauncherUI"]),
        .executableTarget(name: "VelaDesigner", dependencies: ["VelaCore", "VelaLauncherUI"]),
        .executableTarget(name: "VelaProfiler", dependencies: ["VelaCore"]),
        .testTarget(name: "VelaCoreTests", dependencies: ["VelaCore"]),
        .testTarget(name: "VelaLauncherUITests", dependencies: ["VelaLauncherUI"]),
        .testTarget(name: "VelaDesignerTests", dependencies: ["VelaDesigner", "VelaCore"]),
        .testTarget(name: "VelaProfilerTests", dependencies: ["VelaProfiler"]),
    ],
    swiftLanguageModes: [.v5]
)
