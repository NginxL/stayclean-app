// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "StayClean",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "StayCleanCore", targets: ["StayCleanCore"])
    ],
    targets: [
        .target(name: "StayCleanCore"),
        .testTarget(name: "StayCleanCoreTests", dependencies: ["StayCleanCore"])
    ]
)
