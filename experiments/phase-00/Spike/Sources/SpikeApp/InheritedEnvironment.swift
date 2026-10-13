/// Variables that an outer agent or terminal sets for its own child processes.
///
/// They reach the app when it is started from such a terminal (`open` passes
/// the terminal's environment) and must not reach the CLIs the app runs: they
/// mark the child as nested in another agent, point it at that agent's
/// sockets, or name a different terminal. User settings that share a prefix
/// (`CODEX_HOME`, `CLAUDE_CODE_USE_BEDROCK`, `CLAUDE_CODE_OAUTH_TOKEN`, ...)
/// are kept, so only exact names are listed for the agents.
///
/// The names were observed on 2026-10-13: the environment Claude Code gives
/// its child processes, and the strings of the Codex 0.162.1 binary.
enum InheritedEnvironment {
    private static let names: Set<String> = [
        // Claude Code
        "CLAUDECODE", "CLAUDE_PID", "CLAUDE_EFFORT", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_EXECPATH",
        "CLAUDE_CODE_SESSION_ID", "CLAUDE_CODE_CHILD_SESSION", "CLAUDE_CODE_SESSION_ATTENDED",
        "CLAUDE_CODE_MESSAGING_SOCKET", "CLAUDE_CODE_MESSAGING_TOKEN",
        // Codex: sandbox and thread markers of commands Codex runs
        "CODEX_SANDBOX", "CODEX_SANDBOX_NETWORK_DISABLED", "CODEX_THREAD_ID", "CODEX_SESSION_ID", "CODEX_CI",
        // Terminal identity of iTerm2 and Terminal.app
        "TERM_PROGRAM_VERSION", "TERM_SESSION_ID", "TERM_FEATURES", "LC_TERMINAL", "LC_TERMINAL_VERSION",
    ]

    private static let prefixes = [
        "ITERM_",
        // Set by the package-manager launcher of the outer Codex.
        "CODEX_MANAGED_BY_",
        // The app's own variables from an outer AIDesk session.
        "AIDESK_",
    ]

    static func isOuterMarker(_ key: String) -> Bool {
        names.contains(key) || prefixes.contains { key.hasPrefix($0) }
    }
}
