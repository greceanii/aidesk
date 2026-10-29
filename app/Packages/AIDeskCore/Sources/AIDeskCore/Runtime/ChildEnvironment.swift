import Foundation

/// The exact environment of a run's process (phase 02.3, 02.4,
/// `CLI-INTEGRATION.md`, "Launch and environment").
///
/// It starts from the app's own environment without the variables that do not
/// belong to the child, then sets PATH, LANG, the terminal identity (ADR-003)
/// and the run's IDs (ADR-005). The result is passed to the child as it is;
/// it is never stored or logged in full (`AGENTS.md`, rule 9).
public enum ChildEnvironment {
    public static let terminalIdentity = [
        "TERM": "xterm-256color",
        "COLORTERM": "truecolor",
        "TERM_PROGRAM": "AIDesk",
        // The terminal shows OSC 8 hyperlinks: Claude Code prints its links as
        // such only when told (`supports-hyperlinks` does not know AIDesk; F1).
        "FORCE_HYPERLINK": "1",
    ]

    public static let sessionIDVariable = "AIDESK_SESSION_ID"
    public static let runIDVariable = "AIDESK_RUN_ID"

    /// - Parameters:
    ///   - appEnvironment: the app's own environment.
    ///   - path: PATH for the child, from the login shell.
    ///   - lang: LANG when the app has no locale variables (a launch from Finder has none).
    ///   - overrides: variables the user set for this session. They win over
    ///     everything except the app's own variables, which always name this
    ///     app and this run.
    ///   - agent: the hook variables of the agent adapter (`AIDESK_HOOK`,
    ///     `AIDESK_EVENTS_SOCKET`, phase 04).
    public static func make(
        appEnvironment: [String: String], path: String, lang: String, run: RunIdentity?,
        overrides: [String: String] = [:], agent: [String: String] = [:]
    ) -> [String: String] {
        var environment = appEnvironment.filter { key, _ in !isExcluded(key) }
        environment["PATH"] = path
        let hasLocale = ["LANG", "LC_ALL", "LC_CTYPE"].contains { environment[$0] != nil }
        if !hasLocale {
            environment["LANG"] = lang
        }
        environment.merge(terminalIdentity) { _, identity in identity }
        environment.merge(overrides.filter { !$0.key.hasPrefix("AIDESK_") }) { _, override in override }
        environment.merge(agent) { _, own in own }
        if let run {
            environment[sessionIDVariable] = run.session.description
            environment[runIDVariable] = run.run.description
        }
        return environment
    }

    /// True for a variable the child must not inherit from the app.
    public static func isExcluded(_ key: String) -> Bool {
        excludedNames.contains(key) || excludedPrefixes.contains { key.hasPrefix($0) }
    }

    /// Variables an outer agent, terminal, multiplexer, editor, debugger or
    /// shell sets for its own children. They reach the app when it is started
    /// from a terminal or from Xcode (`open` and the debugger pass their
    /// environment on) and would mark the CLI as nested in another agent or in
    /// tmux, point it at sockets of that agent or editor (VS Code's Git
    /// askpass), name a different terminal or inject debugging libraries. User settings
    /// that share a prefix (`CODEX_HOME`, `CLAUDE_CODE_USE_BEDROCK`,
    /// `CLAUDE_CODE_OAUTH_TOKEN`, ...) are kept, so agents are matched by exact
    /// name only. The agent names are the spike's `InheritedEnvironment`
    /// (observed 2026-10-13: Claude Code's child environment, the strings of
    /// the Codex 0.162.1 binary).
    private static let excludedNames: Set<String> = [
        // Claude Code
        "CLAUDECODE", "CLAUDE_PID", "CLAUDE_EFFORT", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_EXECPATH",
        "CLAUDE_CODE_SESSION_ID", "CLAUDE_CODE_CHILD_SESSION", "CLAUDE_CODE_SESSION_ATTENDED",
        "CLAUDE_CODE_MESSAGING_SOCKET", "CLAUDE_CODE_MESSAGING_TOKEN",
        // Codex: sandbox and thread markers of the commands Codex runs
        "CODEX_SANDBOX", "CODEX_SANDBOX_NETWORK_DISABLED", "CODEX_THREAD_ID", "CODEX_SESSION_ID", "CODEX_CI",
        // Terminal identity of iTerm2 and Terminal.app
        "TERM_PROGRAM_VERSION", "TERM_SESSION_ID", "TERM_FEATURES", "LC_TERMINAL", "LC_TERMINAL_VERSION",
        // Terminals inside editors (JetBrains, Emacs) and VS Code's Git askpass
        "TERMINAL_EMULATOR", "INSIDE_EMACS", "GIT_ASKPASS",
        // Multiplexers: tmux and screen refuse to nest when they see these.
        "TMUX", "TMUX_PANE", "STY",
        // State of the shell the app was started from; the child's shell sets its own.
        "PWD", "OLDPWD", "SHLVL", "_",
        // What Xcode and the debugger add to a launched app.
        "NSUnbufferedIO", "OS_ACTIVITY_DT_MODE", "IDE_DISABLED_OS_ACTIVITY_DT_MODE", "MallocNanoZone",
        "CA_DEBUG_TRANSACTIONS", "CA_ASSERT_MAIN_THREAD_TRANSACTIONS",
    ]

    private static let excludedPrefixes = [
        // Other terminals, the Zellij multiplexer and VS Code's terminal
        "ITERM_", "KITTY_", "WEZTERM_", "GHOSTTY_", "ALACRITTY_", "ZELLIJ", "VSCODE_",
        // Set by the package-manager launcher of an outer Codex.
        "CODEX_MANAGED_BY_",
        // The app's own variables from an outer AIDesk session.
        "AIDESK_",
        // Library injection by the debugger and test runner (libMainThreadChecker
        // and others) must not reach the user's programs.
        "DYLD_", "__XPC_DYLD_", "__XCODE_", "XCTest", "XCODE_",
    ]
}

/// The LANG a session gets when the app has no locale variables (phase 00:
/// a launch from Finder has none).
///
/// It follows the system region and language, as Terminal.app does, but only
/// names a locale macOS has: `ru_MD.UTF-8` does not exist, so `ru_MD` gives
/// `ru_RU.UTF-8`. Without any match it is `en_US.UTF-8`.
public enum SessionLocale {
    public static let fallback = "en_US.UTF-8"

    /// - Parameters:
    ///   - identifier: a locale identifier such as `ru_MD`, `pt-BR` or `en_US@rg=gbzzzz`.
    ///   - available: the locale names of the system (`/usr/share/locale`).
    public static func lang(for identifier: String, available: Set<String>) -> String {
        let base = identifier.split(separator: "@").first.map(String.init) ?? identifier
        let parts = base.replacing("-", with: "_").split(separator: "_").map(String.init)
        guard let language = parts.first?.lowercased(), !language.isEmpty else { return fallback }
        let region = parts.dropFirst().last { $0.count == 2 && $0.allSatisfy(\.isLetter) }?.uppercased()
        var candidates: [String] = []
        if let region { candidates.append("\(language)_\(region).UTF-8") }
        // The region that usually goes with the language: ru_RU, de_DE, but en_US, uk_UA.
        candidates.append("\(language)_\(usualRegion[language] ?? language.uppercased()).UTF-8")
        candidates += available.filter { $0.hasPrefix("\(language)_") && $0.hasSuffix(".UTF-8") }.sorted()
        return candidates.first(where: available.contains) ?? fallback
    }

    private static let usualRegion = [
        "en": "US", "zh": "CN", "ja": "JP", "ko": "KR", "uk": "UA", "cs": "CZ", "da": "DK", "el": "GR",
        "he": "IL", "sv": "SE", "nb": "NO", "ca": "ES",
    ]

    /// The locales installed on this Mac.
    public static func installedLocales(directory: String = "/usr/share/locale") -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? [])
    }
}
