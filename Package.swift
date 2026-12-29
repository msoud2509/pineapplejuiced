// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Pineapplejuiced",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.1"),
    ],
    targets: [
        .executableTarget(
            name: "Pineapplejuiced",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            resources: [.process("Resources")],
            // Where Sparkle.framework is in the packaged app, and with `swift run`.
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path"]),
            ]
        ),
        .testTarget(name: "PineapplejuicedTests", dependencies: ["Pineapplejuiced"]),
    ]
)
