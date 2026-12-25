// swift-tools-version:5.6
import PackageDescription

let package = Package(
    name: "InputMethodIndicator",
    platforms: [
        .macOS(.v11)
    ],
    products: [
        .library(
            name: "InputMethodIndicatorCore",
            targets: ["InputMethodIndicatorCore"]
        ),
        .executable(
            name: "InputMethodIndicator",
            targets: ["InputMethodIndicator"]
        )
    ],
    targets: [
        .target(
            name: "InputMethodIndicatorCore",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("AppKit")
            ]
        ),
        .executableTarget(
            name: "InputMethodIndicator",
            dependencies: ["InputMethodIndicatorCore"],
            linkerSettings: [
                .linkedFramework("AppKit")
            ]
        ),
        .testTarget(
            name: "InputMethodIndicatorCoreTests",
            dependencies: ["InputMethodIndicatorCore"]
        )
    ]
)
