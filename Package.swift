// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Pineapplejuiced",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Pineapplejuiced", resources: [.process("Resources")]),
        .testTarget(name: "PineapplejuicedTests", dependencies: ["Pineapplejuiced"]),
    ]
)
