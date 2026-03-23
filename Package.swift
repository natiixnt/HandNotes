// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CarNotes",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "CarNotes",
            path: "HandNotes",
            resources: [
                .process("Assets.xcassets")
            ]
        )
    ]
)
