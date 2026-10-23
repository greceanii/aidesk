import Foundation

/// The local diagnostics export (phase 10, 10.9): versions and counters a
/// person can attach to a bug report by their own choice. Nothing is sent
/// anywhere and nothing is attached automatically.
///
/// What it never holds: terminal output or history, the environment,
/// project or session names, notes, file paths, and anything that looks
/// like a token. The caller passes only versions and numbers; every value
/// still goes through `redact`, so a problem text that names a path or a
/// key cannot carry it into the file.
public struct DiagnosticReport: Hashable, Sendable {
    public struct Section: Hashable, Sendable {
        public let title: String
        public let items: [LaunchDiagnostics.Item]

        public init(title: String, items: [LaunchDiagnostics.Item]) {
            self.title = title
            self.items = items
        }
    }

    public let createdAt: Date
    public let sections: [Section]

    public init(createdAt: Date, sections: [Section], homeDirectory: String? = NSHomeDirectory()) {
        self.createdAt = createdAt
        self.sections = sections.map { section in
            Section(
                title: section.title,
                items: section.items.map {
                    LaunchDiagnostics.Item(name: $0.name, value: Self.redact($0.value, homeDirectory: homeDirectory))
                })
        }
    }

    /// The file's text: a heading, what it leaves out, then one line per item.
    public var text: String {
        var lines = [
            "AIDesk diagnostics",
            "Created: \(createdAt.formatted(.iso8601))",
            "Holds versions and counters only: no terminal output or history, no environment, no names, "
                + "no notes, no paths, no tokens.",
        ]
        for section in sections {
            lines.append("")
            lines.append("[\(section.title)]")
            for item in section.items { lines.append("\(item.name): \(item.value)") }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Removes what must not leave the Mac: the home directory, every
    /// absolute path, and strings shaped like keys or tokens.
    public static func redact(_ value: String, homeDirectory: String?) -> String {
        var text = value
        if let home = homeDirectory, home.count > 1 {
            text = text.replacingOccurrences(of: home, with: "~")
        }
        for (pattern, replacement) in patterns {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return text
    }

    /// Tokens first (they may sit inside a path), then paths.
    private static let patterns: [(String, String)] = [
        // Anthropic, OpenAI, GitHub, Slack, AWS, Google, JWTs, bearer headers.
        (#"sk-[A-Za-z0-9_\-]{8,}"#, "<token>"),
        (#"(gh[pousr]_|github_pat_)[A-Za-z0-9_]{8,}"#, "<token>"),
        (#"xox[abposr]-[A-Za-z0-9\-]{8,}"#, "<token>"),
        (#"AKIA[0-9A-Z]{16}"#, "<token>"),
        (#"AIza[0-9A-Za-z_\-]{20,}"#, "<token>"),
        (#"eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+"#, "<token>"),
        (#"(?i)(bearer|token|password|secret|api[_-]?key)\s*[:=]\s*\S+"#, "$1: <token>"),
        // Long runs of key-like characters (hex, base64).
        (#"[A-Za-z0-9+/_\-]{40,}={0,2}"#, "<token>"),
        // Absolute and home paths, with or without spaces up to the end of a word list.
        (#"~?/[^\s:;,'"()]+(/[^\s:;,'"()]+)*"#, "<path>"),
    ]
}
