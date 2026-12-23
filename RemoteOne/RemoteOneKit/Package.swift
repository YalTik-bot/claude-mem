// swift-tools-version: 6.0
import PackageDescription

// The engine and the view models live in a package so that the UI cannot reach
// into the networking code, and so that `swift test` runs without a simulator.
let package = Package(
    name: "RemoteOneKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SamsungTVKit", targets: ["SamsungTVKit"]),
        .library(name: "RemoteOneViewModels", targets: ["RemoteOneViewModels"]),
    ],
    targets: [
        .target(name: "SamsungTVKit"),
        .target(name: "RemoteOneViewModels", dependencies: ["SamsungTVKit"]),
        // Stand-ins for the network. Only the tests use them.
        .target(name: "TestSupport", dependencies: ["SamsungTVKit"], path: "Tests/TestSupport"),
        .testTarget(name: "SamsungTVKitTests", dependencies: ["SamsungTVKit", "TestSupport"]),
        .testTarget(name: "RemoteOneViewModelsTests", dependencies: ["RemoteOneViewModels", "TestSupport"]),
    ]
)
