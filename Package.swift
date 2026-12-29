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
        .executableTarget(
            name: "PPTTimer",
            path: "Sources/PPTTimer"
        )
    ]
)
