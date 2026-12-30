// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AnimatedBG",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "AnimatedBG", targets: ["AnimatedBG"])],
    targets: [
        .target(name: "AnimatedBGCore"),
        .target(name: "WallpaperEngine", dependencies: ["AnimatedBGCore"]),
        .target(name: "WallpaperLibrary", dependencies: ["AnimatedBGCore"]),
        .target(name: "PlaybackPolicy", dependencies: ["AnimatedBGCore"]),
        .target(name: "AppUI", dependencies: ["AnimatedBGCore"]),
        .executableTarget(
            name: "AnimatedBG",
            dependencies: ["AnimatedBGCore", "WallpaperEngine", "WallpaperLibrary", "PlaybackPolicy", "AppUI"]
        ),
        // Development tool, not part of the app.
        .executableTarget(name: "EnergyBenchmark", dependencies: ["AnimatedBGCore", "WallpaperEngine"]),
        .testTarget(name: "AnimatedBGCoreTests", dependencies: ["AnimatedBGCore"]),
        .testTarget(name: "WallpaperEngineTests", dependencies: ["WallpaperEngine"]),
        .testTarget(name: "WallpaperLibraryTests", dependencies: ["WallpaperLibrary"]),
        .testTarget(name: "PlaybackPolicyTests", dependencies: ["PlaybackPolicy"]),
        .testTarget(name: "AppUITests", dependencies: ["AppUI"]),
    ]
)
