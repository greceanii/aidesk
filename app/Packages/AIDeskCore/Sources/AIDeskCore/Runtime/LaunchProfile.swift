import Foundation

/// What the user asked to start, before the launch profile resolves it.
///
/// The program, its arguments and the working directory are separate values:
/// nothing is ever joined into one command string (`CLI-INTEGRATION.md`,
/// "Launch and environment", item 5).
public struct LaunchRequest: Hashable, Sendable {
    public var provider: SessionProvider
    public var workingDirectory: String
    /// Arguments after the program itself, for example `--resume <id>`.
    public var arguments: [String]
    /// Variables the user explicitly set for this session.
    public var environmentOverrides: [String: String]
    /// Where the agent's hooks send events; nil when hooks are off for the
    /// provider or the app cannot receive them (ADR-005).
    public var hooks: HookEndpoint?
    /// Why `hooks` is nil although the user wants hooks.
    public var hooksUnavailable: String?
    /// Continue this agent conversation (provider resume, ADR-002): a new
    /// run of the CLI with its own resume, never a reattach to a process.
    public var resume: ProviderSessionRef?
    /// Codex without its sandbox and approvals (phase 21, F31); ignored for
    /// any other provider.
    public var fullAccess: Bool

    public init(
        provider: SessionProvider, workingDirectory: String, arguments: [String] = [],
        environmentOverrides: [String: String] = [:], hooks: HookEndpoint? = nil, hooksUnavailable: String? = nil,
        resume: ProviderSessionRef? = nil, fullAccess: Bool = false
    ) {
        self.provider = provider
        self.workingDirectory = workingDirectory
        self.arguments = arguments
        self.environmentOverrides = environmentOverrides
        self.hooks = hooks
        self.hooksUnavailable = hooksUnavailable
        self.resume = resume
        self.fullAccess = fullAccess
    }
}

/// A launch ready for the PTY: an absolute executable, its arguments, the
/// working directory and the complete child environment.
public struct ResolvedLaunch: Hashable, Sendable {
    /// Absolute path. For a CLI this is usually the login shell that `exec`s
    /// the CLI (`LoginShell.wrapperArguments`), so the shell PID is the CLI PID.
    public var executable: String
    public var arguments: [String]
    public var workingDirectory: String
    /// Exactly what the child gets; nothing else is inherited. It is never
    /// stored in full (`AGENTS.md`, rule 9).
    public var environment: [String: String]
    /// The agent's own session reference when the launch sets it, such as the
    /// UUID passed to `claude --session-id` (phase 02.4). Saved for provider
    /// resume; nil when the provider assigns its own (Codex) or for a shell.
    public var providerSessionRef: ProviderSessionRef?
    /// How the program ends by itself when the user stops the run gracefully.
    public var gracefulStop: GracefulStop
    /// Whether the agent's hooks are attached to this launch (phase 04).
    public var hooks: HookAttachment
    /// Whether Cmd+V with only an image on the clipboard is passed on as
    /// Ctrl+V: Claude Code and Codex read the image from the clipboard
    /// themselves on Ctrl+V; a shell would take it as a quoted insert (F2).
    public var pastesImagesWithControlV: Bool
    /// Whether the app looks in the output for commands the agent suggests
    /// the user run with `!` (phase 21, F26): Claude Code and Codex.
    public var findsSuggestedCommands: Bool

    public init(
        executable: String, arguments: [String], workingDirectory: String, environment: [String: String],
        providerSessionRef: ProviderSessionRef? = nil, gracefulStop: GracefulStop = .hangUp,
        hooks: HookAttachment = .none, pastesImagesWithControlV: Bool = false, findsSuggestedCommands: Bool = false
    ) {
        self.executable = executable
        self.arguments = arguments
        self.workingDirectory = workingDirectory
        self.environment = environment
        self.providerSessionRef = providerSessionRef
        self.gracefulStop = gracefulStop
        self.hooks = hooks
        self.pastesImagesWithControlV = pastesImagesWithControlV
        self.findsSuggestedCommands = findsSuggestedCommands
    }
}

/// How a program is asked to end by itself (`StopMode.graceful`).
public enum GracefulStop: Hashable, Sendable {
    /// Ctrl+C as the user would press it, at most `times` presses. Claude Code
    /// and Codex exit with code 0 on the second press with an empty input
    /// field, after ending their MCP servers; the first press of a non-empty
    /// field clears it (phase 00, 00.7 and 00.9).
    case interruptKeys(times: Int)
    /// SIGHUP to the leader, as a terminal does when its window closes: a
    /// shell passes it to its jobs and exits.
    case hangUp
}

/// Why a launch cannot start. Shown to the user as a diagnostic; the session
/// does not pretend to run.
public enum LaunchProblem: Error, Hashable, Sendable {
    case executableNotFound(SessionProvider, searchedDirectories: [String])
    case notExecutable(path: String)
    case workingDirectoryMissing(path: String)
    case workingDirectoryNotAccessible(path: String)
    /// The login shell could not report PATH (timeout, broken startup files).
    case shellEnvironmentUnavailable(reason: String)
    case spawnFailed(errno: Int32)
    /// A resume of another provider's session, or of a shell.
    case resumeNotSupported(SessionProvider)
    /// The saved session reference is not a session's name (SEC-03).
    case invalidSessionReference
}

/// Turns a launch request into a resolved launch (phase 02.3).
///
/// The launch from Finder has PATH `/usr/bin:/bin:/usr/sbin:/sbin`, no LANG
/// and cwd `/` (phase 00, 00.11). A resolver therefore:
/// - takes PATH once from the user's login shell and caches it;
/// - takes LANG from the system locale;
/// - finds the CLI by absolute path outside the Finder PATH
///   (`~/.local/bin`, `/opt/homebrew/bin`);
/// - removes the variables of an outer agent or terminal by exact name;
/// - adds `AIDESK_SESSION_ID`, `AIDESK_RUN_ID` and the terminal identity
///   (ADR-003: `TERM=xterm-256color`, `COLORTERM=truecolor`, `TERM_PROGRAM=AIDesk`).
public protocol LaunchProfileResolver: Sendable {
    func resolve(_ request: LaunchRequest, for run: RunIdentity) async throws(LaunchProblem) -> ResolvedLaunch
}

extension LaunchProblem: CustomStringConvertible {
    /// The message shown to the user. Paths are shown as they are: they are
    /// the user's own and explain what to fix.
    public var description: String {
        switch self {
        case .executableNotFound(let provider, let directories):
            let searched = directories.isEmpty ? "" : " Searched: \(directories.joined(separator: ", "))."
            return provider == .shell
                ? "The login shell of this user is not set." : "\(provider.rawValue) was not found.\(searched)"
        case .notExecutable(let path):
            return "\(path) is not executable."
        case .workingDirectoryMissing(let path):
            return "There is no directory at \(path)."
        case .workingDirectoryNotAccessible(let path):
            return "The directory \(path) cannot be opened (permissions)."
        case .shellEnvironmentUnavailable(let reason):
            return "The login shell environment is unavailable: \(reason)."
        case .spawnFailed(let code):
            return "The process could not be started: \(String(cString: strerror(code)))."
        case .resumeNotSupported(let provider):
            return "A \(provider.rawValue) session cannot be resumed this way."
        case .invalidSessionReference:
            return "The saved session reference is not valid, so this session cannot be resumed. Start a new one."
        }
    }
}
