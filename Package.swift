// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "StepUp",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "StepUp", targets: ["StepUp"])],
    targets: [
        .target(name: "StepCore"),
        .executableTarget(name: "StepUp", dependencies: ["StepCore"]),
        .testTarget(name: "StepCoreTests", dependencies: ["StepCore"])
    ]
)
