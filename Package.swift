// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "MagicStudy", platforms: [.macOS(.v14)],
    products: [.executable(name: "MagicStudy", targets: ["MagicStudy"])],
    targets: [
        .executableTarget(name: "MagicStudy", resources: [.copy("Resources/room-final.png")], swiftSettings: [.swiftLanguageMode(.v5)])
    ]
)
