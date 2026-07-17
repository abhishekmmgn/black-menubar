// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "BlackMenubar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "menubarctl", targets: ["menubarctl"])
    ],
    targets: [
        .executableTarget(name: "menubarctl")
    ]
)
