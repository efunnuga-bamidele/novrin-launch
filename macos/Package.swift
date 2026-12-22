// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "novrin-launch",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../novrin-kit")],
    targets: [
        .target(name: "LaunchCore", dependencies: [.product(name: "NovrinKit", package: "novrin-kit")]),
        .executableTarget(name: "NovrinLaunch", dependencies: [
            "LaunchCore", .product(name: "NovrinKit", package: "novrin-kit"), .product(name: "NovrinUI", package: "novrin-kit"),
        ]),
        .testTarget(name: "LaunchCoreTests", dependencies: ["LaunchCore"]),
    ],
    swiftLanguageModes: [.v6]
)
