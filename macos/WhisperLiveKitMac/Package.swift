// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "WhisperLiveKitMac",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "WhisperLiveKitMac", targets: ["WhisperLiveKitMac"])
    ],
    targets: [
        .target(name: "DesktopBridge"),
        .testTarget(name: "WhisperLiveKitMacTests", dependencies: ["WhisperLiveKitMac"]),
        .executableTarget(
            name: "WhisperLiveKitMac",
            dependencies: ["DesktopBridge"],
            path: "Sources/WhisperLiveKitMac",
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Resources/Info.plist"
                ])
            ]
        )
    ]
)
