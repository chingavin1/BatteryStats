// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "BatteryStats",
    platforms: [
        .macOS(.v12)
    ],
    targets: [
        .executableTarget(
            name: "BatteryStats",
            path: "Sources/BatteryStats"
        )
    ]
)
