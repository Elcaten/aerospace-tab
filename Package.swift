// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "AeroSpaceTab",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "AeroSpaceTab",
            targets: ["AeroSpaceTab"]
        )
    ],
    targets: [
        .executableTarget(
            name: "AeroSpaceTab",
            dependencies: ["AeroSpaceTabCore", "AeroSpaceTabFeatures"],
            path: "AeroSpaceTab/Sources/App"
        ),
        .target(
            name: "AeroSpaceTabCore",
            dependencies: [],
            path: "AeroSpaceTab/Sources/Core"
        ),
        .target(
            name: "AeroSpaceTabFeatures",
            dependencies: ["AeroSpaceTabCore"],
            path: "AeroSpaceTab/Sources/Features"
        ),
        .testTarget(
            name: "AeroSpaceTabTests",
            dependencies: ["AeroSpaceTabCore", "AeroSpaceTabFeatures"],
            path: "AeroSpaceTabTests"
        )
    ]
)
