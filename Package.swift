// swift-tools-version: 6.2
import PackageDescription

// Exercise the exact parser, slicing and exporter code without an iOS simulator.
let sdk = Target.Dependency.product(name: "FITSwiftSDK", package: "fit-swift-sdk")
let package = Package(
    name: "FitSwissArmyKnife",
    platforms: [.macOS(.v13), .iOS(.v16)],
    dependencies: [
        .package(url: "https://github.com/garmin/fit-swift-sdk.git", exact: "21.192.0")
    ],
    targets: [
        .target(name: "FitCore", dependencies: [sdk], path: "FIT瑞士军刀",
                exclude: ["ContentView.swift", "FIT____App.swift", "Assets.xcassets"]),
        .testTarget(name: "FitCoreTests", dependencies: ["FitCore", sdk], path: "Tests")
    ]
)
