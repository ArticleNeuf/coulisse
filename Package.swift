// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Coulisse",
    platforms: [.iOS(.v26), .tvOS(.v26)],
    products: [.library(name: "Coulisse", targets: ["Coulisse"])],
    targets: [
        .target(name: "Coulisse", resources: [.process("Resources")]),
        .testTarget(name: "CoulisseTests", dependencies: ["Coulisse"]),
    ]
)
