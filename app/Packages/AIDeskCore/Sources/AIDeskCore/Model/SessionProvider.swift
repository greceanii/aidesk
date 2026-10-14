/// The program a session runs.
public enum SessionProvider: String, Hashable, Sendable, Codable, CaseIterable {
    /// The user's login shell.
    case shell
    /// Claude Code CLI.
    case claude
    /// Codex CLI.
    case codex
}
