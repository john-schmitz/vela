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
        .target(name: "VelaProfiling", dependencies: ["VelaCore", "VelaLauncherUI"]),
        .executableTarget(name: "VelaApp", dependencies: ["VelaCore", "VelaLauncherUI"]),
        .executableTarget(name: "VelaDesigner", dependencies: ["VelaCore", "VelaLauncherUI"]),
        .executableTarget(name: "VelaProfiler", dependencies: ["VelaProfiling"]),
        .testTarget(name: "VelaCoreTests", dependencies: ["VelaCore"]),
        .testTarget(name: "VelaLauncherUITests", dependencies: ["VelaLauncherUI"]),
        .testTarget(name: "VelaDesignerTests", dependencies: ["VelaDesigner", "VelaCore"]),
        .testTarget(name: "VelaProfilingTests", dependencies: ["VelaProfiling", "VelaCore"]),
    ],
    swiftLanguageModes: [.v5]
)
