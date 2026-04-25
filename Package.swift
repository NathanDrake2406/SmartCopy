// swift-tools-version: 5.8
import PackageDescription

let package = Package(
    name: "SmartCopy",
    platforms: [
        .macOS(.v12)
    ],
    products: [
        .executable(name: "SmartCopy", targets: ["SmartCopy"])
    ],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "1.17.0")
    ],
    targets: [
        .executableTarget(
            name: "SmartCopy",
            dependencies: ["KeyboardShortcuts"],
            path: "SmartCopy",
            sources: ["SmartCopyApp.swift"]
        )
    ]
)
