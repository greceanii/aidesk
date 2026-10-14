// swift-tools-version: 6.2
import PackageDescription

// The domain of AIDesk: identifiers, state, events and the interfaces of the
// runtime, terminal, store, agents, attention, files and Git.
//
// This package must not depend on SwiftUI, AppKit or the terminal engine
// (`Scripts/lint.sh` checks the imports), so the domain can be built and
// tested without the UI.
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
        // Helpers for tests only: fixture processes and deterministic clocks / IDs.
        .library(name: "AIDeskTestSupport", targets: ["AIDeskTestSupport"]),
    ],
    targets: [
        .target(name: "AIDeskCore"),
        .target(name: "AIDeskTestSupport", dependencies: ["AIDeskCore"]),
        .testTarget(name: "AIDeskCoreTests", dependencies: ["AIDeskCore", "AIDeskTestSupport"]),
        .testTarget(name: "AIDeskTestSupportTests", dependencies: ["AIDeskTestSupport"]),
    ],
    swiftLanguageModes: [.v6]
)
