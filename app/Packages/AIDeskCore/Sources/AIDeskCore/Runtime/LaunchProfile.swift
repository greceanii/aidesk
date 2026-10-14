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

    public init(
        provider: SessionProvider, workingDirectory: String, arguments: [String] = [],
        environmentOverrides: [String: String] = [:]
    ) {
        self.provider = provider
        self.workingDirectory = workingDirectory
        self.arguments = arguments
        self.environmentOverrides = environmentOverrides
    }
}

/// A launch ready for the PTY: an absolute executable, its arguments, the
/// working directory and the complete child environment.
public struct ResolvedLaunch: Hashable, Sendable {
    /// Absolute path. For a CLI this is usually the login shell that `exec`s
    /// the CLI (`zsh -l -c 'exec "$@"' zsh <cli> <args…>`), so the shell PID
    /// is the CLI PID.
    public var executable: String
    public var arguments: [String]
    public var workingDirectory: String
    /// Exactly what the child gets; nothing else is inherited. It is never
    /// stored in full (`AGENTS.md`, rule 9).
    public var environment: [String: String]

    public init(executable: String, arguments: [String], workingDirectory: String, environment: [String: String]) {
        self.executable = executable
        self.arguments = arguments
        self.workingDirectory = workingDirectory
        self.environment = environment
    }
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
