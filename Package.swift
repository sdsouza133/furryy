// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Furryy",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Furryy", targets: ["Furryy"]),
        .library(name: "FurryyCore", targets: ["FurryyCore"]),
    ],
    targets: [
        // Pure logic: models, pet brain, reminders, chat engines, storage. No UI imports.
        .target(
            name: "FurryyCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // The macOS app: windows, drawing, system integration.
        .executableTarget(
            name: "Furryy",
            dependencies: ["FurryyCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "FurryyCoreTests",
            dependencies: ["FurryyCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
