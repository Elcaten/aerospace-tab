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
            dependencies: ["AeroSpaceTabCore"],
            path: "AeroSpaceTab/Sources/App"
        ),
        .target(
            name: "AeroSpaceTabCore",
            dependencies: [],
            path: "AeroSpaceTab/Sources/Core"
        ),
        .testTarget(
            name: "AeroSpaceTabTests",
            dependencies: ["AeroSpaceTabCore"],
            path: "AeroSpaceTabTests"
        )
    ]
)
