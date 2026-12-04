// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Cliprove",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Cliprove", targets: ["Cliprove"])],
    targets: [
        .target(name: "ClipboardCore"),
        .executableTarget(name: "Cliprove", dependencies: ["ClipboardCore"]),
        .testTarget(name: "ClipboardCoreTests", dependencies: ["ClipboardCore"]),
        .testTarget(name: "CliproveTests", dependencies: ["Cliprove", "ClipboardCore"])
    ]
)
