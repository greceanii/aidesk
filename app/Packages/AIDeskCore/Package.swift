// swift-tools-version: 6.2
import PackageDescription

// The domain of AIDesk: identifiers, state, events and the interfaces of the
// runtime, terminal, store, agents, attention, files and Git.
//
// `AIDeskCore` must not depend on SwiftUI, AppKit or the terminal engine
// (`Scripts/lint.sh` checks the imports), so the domain can be built and
// tested without the UI. `AIDeskStore` (phase 05) is the SQLite store next to
// it, the only target that uses GRDB (ADR-004).
//
// Warnings are errors when the package is built on its own
// (`swift build -Xswiftc -warnings-as-errors`, `Scripts/test.sh`). It is not set
// here: Xcode builds package targets with `-suppress-warnings`, which conflicts
// with `.treatAllWarnings(as: .error)`.

let package = Package(
    name: "AIDeskCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "AIDeskCore", targets: ["AIDeskCore"]),
        .library(name: "AIDeskStore", targets: ["AIDeskStore"]),
        // Helpers for tests only: fixture processes and deterministic clocks / IDs.
        .library(name: "AIDeskTestSupport", targets: ["AIDeskTestSupport"]),
    ],
    dependencies: [
        // ADR-004: exact pin, checked by `Scripts/verify-dependencies.sh`.
        .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.11.1")
    ],
    targets: [
        .target(name: "AIDeskCore"),
        .target(
            name: "AIDeskStore",
            dependencies: ["AIDeskCore", .product(name: "GRDB", package: "GRDB.swift")]),
        .target(name: "AIDeskTestSupport", dependencies: ["AIDeskCore"]),
        .testTarget(name: "AIDeskCoreTests", dependencies: ["AIDeskCore", "AIDeskTestSupport"]),
        .testTarget(
            name: "AIDeskStoreTests",
            dependencies: [
                "AIDeskStore", "AIDeskCore", "AIDeskTestSupport", .product(name: "GRDB", package: "GRDB.swift"),
            ]),
        .testTarget(name: "AIDeskTestSupportTests", dependencies: ["AIDeskTestSupport"]),
    ],
    swiftLanguageModes: [.v6]
)
