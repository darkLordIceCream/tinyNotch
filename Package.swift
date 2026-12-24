// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TinyNotch",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "TinyNotchCore", targets: ["TinyNotchCore"]),
        .executable(name: "TinyNotchApp", targets: ["TinyNotchApp"])
    ],
    targets: [
        .target(
            name: "TinyNotchCore"
        ),
        .executableTarget(
            name: "TinyNotchApp",
            dependencies: ["TinyNotchCore"],
            resources: [
                .copy("Resources/Skins")
            ]
        ),
        .testTarget(
            name: "TinyNotchCoreTests",
            dependencies: ["TinyNotchCore"]
        )
    ]
)
