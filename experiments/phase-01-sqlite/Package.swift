// swift-tools-version: 6.2
import PackageDescription

// Phase 01 experiment for ADR-004: does GRDB fit the store of phase 05?
// Throwaway; the app does not depend on it.
let package = Package(
    name: "SQLiteProbe",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.11.1")
    ],
    targets: [
        .target(
            name: "SQLiteProbe",
            dependencies: [.product(name: "GRDB", package: "GRDB.swift")],
            swiftSettings: [.treatAllWarnings(as: .error)]),
        .testTarget(
            name: "SQLiteProbeTests",
            dependencies: ["SQLiteProbe", .product(name: "GRDB", package: "GRDB.swift")],
            swiftSettings: [.treatAllWarnings(as: .error)]),
    ],
    swiftLanguageModes: [.v6]
)
