// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PPTTimer",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "PPTTimer", targets: ["PPTTimer"])
    ],
    targets: [
        .target(
            name: "PPTTimerCore",
            path: "Sources/PPTTimerCore"
        ),
        .executableTarget(
            name: "PPTTimer",
            dependencies: ["PPTTimerCore"],
            path: "Sources/PPTTimer"
        ),
        .executableTarget(
            name: "PPTTimerTests",
            dependencies: ["PPTTimerCore"],
            path: "Tests/PPTTimerTests"
        )
    ]
)
