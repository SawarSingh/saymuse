// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Saymuse",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", from: "1.1.1"),
    ],
    targets: [
        .executableTarget(
            name: "Saymuse",
            dependencies: [.product(name: "WhisperKit", package: "WhisperKit")],
            path: "Sources/Saymuse"
        ),
        .testTarget(
            name: "SaymuseTests",
            dependencies: ["Saymuse"],
            path: "Tests/SaymuseTests"
        ),
    ]
)
