// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Uvula",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Uvula",
            path: "Sources/Uvula"
        )
    ]
)
