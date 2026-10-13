// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AIDeskSpike",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Pinned exactly: ADR-003 records the version and the reason.
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.99.0")
    ],
    targets: [
        .executableTarget(
            name: "SpikeApp",
            dependencies: [.product(name: "SwiftTerm", package: "SwiftTerm")]
        ),
        .executableTarget(name: "AIDeskHook"),
    ]
)
