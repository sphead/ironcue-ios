// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RepWiseCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "RepWiseCore", targets: ["RepWiseCore"])],
    targets: [
        .target(name: "RepWiseCore"),
        .testTarget(name: "RepWiseCoreTests", dependencies: ["RepWiseCore"]),
    ]
)
