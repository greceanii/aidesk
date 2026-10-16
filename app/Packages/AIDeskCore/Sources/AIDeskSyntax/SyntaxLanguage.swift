import Foundation

/// A language AIDesk highlights (06.11, ADR-011): the list the user chose.
/// Other files are plain text.
public enum SyntaxLanguage: String, CaseIterable, Hashable, Sendable {
    case php
    case javascript
    case typescript
    case tsx
    case json
    case yaml
    case markdown
    case shell
    case swift
    case css
    case html

    public var displayName: String {
        switch self {
        case .php: "PHP"
        case .javascript: "JavaScript"
        case .typescript: "TypeScript"
        case .tsx: "TSX"
        case .json: "JSON"
        case .yaml: "YAML"
        case .markdown: "Markdown"
        case .shell: "Shell"
        case .swift: "Swift"
        case .css: "CSS"
        case .html: "HTML"
        }
    }

    private static let byExtension: [String: SyntaxLanguage] = [
        "php": .php, "phtml": .php,
        "js": .javascript, "mjs": .javascript, "cjs": .javascript, "jsx": .javascript,
        "ts": .typescript, "mts": .typescript, "cts": .typescript, "tsx": .tsx,
        "json": .json, "jsonc": .json, "lock": .json,
        "yml": .yaml, "yaml": .yaml,
        "md": .markdown, "markdown": .markdown,
        "sh": .shell, "bash": .shell, "zsh": .shell, "command": .shell,
        "swift": .swift,
        "css": .css,
        "html": .html, "htm": .html,
    ]

    /// Shell startup files have no extension.
    private static let byName: [String: SyntaxLanguage] = [
        ".bashrc": .shell, ".bash_profile": .shell, ".profile": .shell, ".zshrc": .shell, ".zprofile": .shell,
        ".zshenv": .shell, ".zlogin": .shell, ".envrc": .shell,
    ]

    /// The language of a file from its name, or from a `#!` line when the
    /// name says nothing; nil for plain text.
    public static func detect(fileName: String, firstLine: String? = nil) -> SyntaxLanguage? {
        if let known = byName[fileName] { return known }
        let fileExtension = (fileName as NSString).pathExtension.lowercased()
        // `composer.lock` is JSON; other `.lock` files (Gemfile.lock, yarn.lock) are not.
        if fileExtension == "lock" { return fileName == "composer.lock" ? .json : nil }
        if let known = byExtension[fileExtension] { return known }
        guard fileExtension.isEmpty, let line = firstLine, line.hasPrefix("#!") else { return nil }
        // "#!/bin/zsh -l" or "#!/usr/bin/env bash": the program, without its folder and flags.
        let words = line.dropFirst(2).split(separator: " ").map { ($0 as Substring).split(separator: "/").last ?? "" }
        let program = words.first == "env" ? words.dropFirst().first { !$0.hasPrefix("-") } : words.first
        switch program.map(String.init) {
        case "sh", "bash", "zsh", "dash", "ksh": return .shell
        case "php": return .php
        case "node": return .javascript
        default: return nil
        }
    }
}
