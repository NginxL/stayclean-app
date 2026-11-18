// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "StayClean",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "StayCleanCore", targets: ["StayCleanCore"]),
        .executable(name: "stayclean", targets: ["stayclean"]),
        .executable(name: "StayCleanApp", targets: ["StayCleanApp"])
    ],
    targets: [
        .target(name: "StayCleanCore"),
        .executableTarget(name: "stayclean", dependencies: ["StayCleanCore"]),
        .executableTarget(name: "StayCleanApp", dependencies: ["StayCleanCore"]),
        .testTarget(name: "StayCleanCoreTests", dependencies: ["StayCleanCore"])
    ]
)
