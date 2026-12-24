// swift-tools-version: 6.2
import PackageDescription

// The domain of AIDesk: identifiers, state, events and the interfaces of the
// runtime, terminal, store, agents, attention, files and Git.
//
// `AIDeskCore` must not depend on SwiftUI, AppKit or the terminal engine
// (`Scripts/lint.sh` checks the imports), so the domain can be built and
// tested without the UI. `AIDeskStore` (phase 05) is the SQLite store next to
// it, the only target that uses GRDB (ADR-004). `AIDeskSyntax` (phase 06) is the
// syntax highlighter, the only target that uses tree-sitter and its grammars
// (ADR-011).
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
        .library(name: "AIDeskSyntax", targets: ["AIDeskSyntax"]),
        // Helpers for tests only: fixture processes and deterministic clocks / IDs.
        .library(name: "AIDeskTestSupport", targets: ["AIDeskTestSupport"]),
    ],
    dependencies: [
        // ADR-004: exact pin, checked by `Scripts/verify-dependencies.sh`.
        .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.11.1"),
        // ADR-011: tree-sitter, its Swift wrapper and one grammar per language,
        // each an exact pin checked by `Scripts/verify-dependencies.sh`.
        // SwiftTreeSitter is pinned by commit: upstream removed the tag 0.25.0.
        .package(
            url: "https://github.com/ChimeHQ/SwiftTreeSitter", revision: "08ef81eb8620617b55b08868126707ad72bf754f"),
        .package(url: "https://github.com/tree-sitter/tree-sitter", exact: "0.25.10"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-php", exact: "0.24.2"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-javascript", exact: "0.23.1"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-typescript", exact: "0.23.2"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-json", exact: "0.24.8"),
        .package(url: "https://github.com/tree-sitter-grammars/tree-sitter-yaml", exact: "0.7.0"),
        .package(url: "https://github.com/tree-sitter-grammars/tree-sitter-markdown", exact: "0.5.3"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-bash", exact: "0.25.0"),
        .package(url: "https://github.com/alex-pinkus/tree-sitter-swift", exact: "0.7.3-with-generated-files"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-css", exact: "0.23.2"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-html", exact: "0.23.2"),
    ],
    targets: [
        .target(name: "AIDeskCore"),
        .target(
            name: "AIDeskStore",
            dependencies: ["AIDeskCore", .product(name: "GRDB", package: "GRDB.swift")]),
        .target(
            name: "AIDeskSyntax",
            dependencies: [
                .product(name: "SwiftTreeSitter", package: "SwiftTreeSitter"),
                .product(name: "TreeSitter", package: "tree-sitter"),
                .product(name: "TreeSitterPHP", package: "tree-sitter-php"),
                .product(name: "TreeSitterJavaScript", package: "tree-sitter-javascript"),
                .product(name: "TreeSitterTypeScript", package: "tree-sitter-typescript"),
                .product(name: "TreeSitterJSON", package: "tree-sitter-json"),
                .product(name: "TreeSitterYAML", package: "tree-sitter-yaml"),
                .product(name: "TreeSitterMarkdown", package: "tree-sitter-markdown"),
                .product(name: "TreeSitterBash", package: "tree-sitter-bash"),
                .product(name: "TreeSitterSwift", package: "tree-sitter-swift"),
                .product(name: "TreeSitterCSS", package: "tree-sitter-css"),
                .product(name: "TreeSitterHTML", package: "tree-sitter-html"),
            ]),
        .target(name: "AIDeskTestSupport", dependencies: ["AIDeskCore"]),
        .testTarget(name: "AIDeskCoreTests", dependencies: ["AIDeskCore", "AIDeskTestSupport"]),
        .testTarget(
            name: "AIDeskStoreTests",
            dependencies: [
                "AIDeskStore", "AIDeskCore", "AIDeskTestSupport", .product(name: "GRDB", package: "GRDB.swift"),
            ]),
        .testTarget(name: "AIDeskTestSupportTests", dependencies: ["AIDeskTestSupport"]),
        .testTarget(name: "AIDeskSyntaxTests", dependencies: ["AIDeskSyntax", "AIDeskTestSupport"]),
    ],
    swiftLanguageModes: [.v6]
)
