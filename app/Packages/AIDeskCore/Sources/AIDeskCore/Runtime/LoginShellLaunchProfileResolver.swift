import Foundation

/// The launch profile of phase 02.3: shell, Claude Code and Codex the way the
/// user's terminal would start them, from an app started by Finder.
///
/// - The shell is the user's login shell, `-l` (interactive, because its
///   stdin is the PTY).
/// - A CLI runs through the login shell (`LoginShell.wrapperArguments`), with
///   the CLI's absolute path, so `.zprofile` applies and the shell PID is the
///   CLI PID (phase 00, 00.11). The wrapper then sets the probed PATH and the
///   session directory again, because the login startup files may change both.
/// - Claude Code gets `--session-id <uuid>` generated in advance (ADR-002,
///   phase 02.4) unless the arguments already name a session; Codex gets
///   `--no-daemon`, so its agent stays a descendant of the PTY (ADR-002).
/// - A resume (phase 05) is `claude --resume <id>` (the session keeps its ID)
///   or `codex resume … <id>` (the subcommand first, its options after it).
/// - A Codex tab started as "Codex — Full Access" (phase 21, F31) gets
///   `CodexAdapter.fullAccessArguments` on every launch, its resume too.
/// - PATH comes from the login shell probe; LANG from the system locale.
public struct LoginShellLaunchProfileResolver: LaunchProfileResolver {
    /// What the resolver knows about the user and the app.
    public struct Host: Sendable {
        public var loginShell: LoginShell?
        public var homeDirectory: String
        public var appEnvironment: [String: String]
        /// LANG for sessions when the app has no locale variables.
        public var lang: String
        /// Searched after PATH. By default where CLIs live outside the Finder
        /// PATH: the Claude Code installer, Homebrew on Apple silicon, Homebrew
        /// on Intel and manual installs.
        public var extraDirectories: [String]

        public init(
            loginShell: LoginShell?, homeDirectory: String, appEnvironment: [String: String], lang: String,
            extraDirectories: [String]? = nil
        ) {
            self.loginShell = loginShell
            self.homeDirectory = homeDirectory
            self.appEnvironment = appEnvironment
            self.lang = lang
            self.extraDirectories =
                extraDirectories ?? [
                    (homeDirectory as NSString).appendingPathComponent(".local/bin"), "/opt/homebrew/bin",
                    "/usr/local/bin",
                ]
        }

        public static func current() -> Host {
            Host(
                loginShell: LoginShell.current(),
                homeDirectory: FileManager.default.homeDirectoryForCurrentUser.path,
                appEnvironment: ProcessInfo.processInfo.environment,
                lang: SessionLocale.lang(for: Locale.current.identifier, available: SessionLocale.installedLocales()))
        }

        /// PATH when the probe failed: the app's own and the usual CLI directories.
        public var fallbackPath: String {
            let own = appEnvironment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
            return (extraDirectories + own.split(separator: ":").map(String.init)).joined(separator: ":")
        }
    }

    public let host: Host
    private let pathSource: any LoginShellPathSource
    private let ids: any IDSource
    /// Hooks and flags of the agent CLIs (phase 04); nil adds none.
    private let agents: AgentAdapters?

    public init(
        host: Host, pathSource: any LoginShellPathSource, ids: any IDSource = RandomIDSource(),
        agents: AgentAdapters? = nil
    ) {
        self.host = host
        self.pathSource = pathSource
        self.ids = ids
        self.agents = agents
    }

    public func resolve(_ request: LaunchRequest, for run: RunIdentity) async throws(LaunchProblem) -> ResolvedLaunch {
        try Self.checkWorkingDirectory(request.workingDirectory)
        if let resume = request.resume, resume.provider != request.provider || request.provider == .shell {
            throw .resumeNotSupported(request.provider)
        }
        guard let shell = host.loginShell else {
            throw .executableNotFound(.shell, searchedDirectories: [])
        }
        switch request.provider {
        case .shell:
            guard FileManager.default.isExecutableFile(atPath: shell.path) else {
                throw .notExecutable(path: shell.path)
            }
            // The shell reads its own startup files, so a failed probe only
            // means the first PATH it sees is the fallback one.
            let path = (try? await pathSource.loginPath()) ?? host.fallbackPath
            return ResolvedLaunch(
                executable: shell.path, arguments: ["-l"] + request.arguments,
                workingDirectory: request.workingDirectory, environment: environment(request, path: path, run: run),
                gracefulStop: .hangUp)
        case .claude, .codex:
            // Checked here too: the database may hold one from before the check.
            if let resume = request.resume, !ProviderSessionRef.isSessionName(resume.value) {
                throw .invalidSessionReference
            }
            let path = try await pathSource.loginPath()
            let name = request.provider == .claude ? "claude" : "codex"
            let cli = try ExecutableLocator.locate(
                name, for: request.provider, path: path, extraDirectories: host.extraDirectories)
            // The agent's hooks and flags come first, the user's arguments
            // (a resume, a subcommand) after them.
            let base = environment(request, path: path, run: run)
            let additions = await agents?.adapter(for: request.provider).launchAdditions(
                for: run,
                context: LaunchContext(
                    executable: cli, workingDirectory: request.workingDirectory, environment: base,
                    hooks: request.hooks, hooksUnavailable: request.hooksUnavailable))
            var arguments = (additions?.arguments ?? []) + request.arguments
            if request.fullAccess, request.provider == .codex {
                arguments = (additions?.arguments ?? []) + CodexAdapter.fullAccessArguments + request.arguments
            }
            var reference: ProviderSessionRef?
            if request.provider == .claude {
                if let resume = request.resume {
                    reference = resume
                    arguments = ["--resume", resume.value] + arguments
                } else if !Self.namesClaudeSession(request.arguments) {
                    let id = ids.makeUUID().uuidString.lowercased()
                    reference = ProviderSessionRef(provider: .claude, value: id)
                    arguments = ["--session-id", id] + arguments
                }
            } else {
                if !request.arguments.contains("--no-daemon") {
                    arguments = ["--no-daemon"] + arguments
                }
                if let resume = request.resume {
                    // `codex resume [OPTIONS] [SESSION_ID]`: the hooks and flags
                    // are options of the subcommand.
                    reference = resume
                    arguments = ["resume"] + arguments + [resume.value]
                }
            }
            return ResolvedLaunch(
                executable: shell.commandWrapper,
                arguments: shell.wrapperArguments(running: cli, arguments, in: request.workingDirectory, path: path),
                workingDirectory: request.workingDirectory,
                environment: environment(request, path: path, run: run, agent: additions?.environment ?? [:]),
                providerSessionRef: reference, gracefulStop: .interruptKeys(times: 3),
                hooks: additions?.hooks ?? .none, pastesImagesWithControlV: true,
                findsSuggestedCommands: true)
        }
    }

    private func environment(
        _ request: LaunchRequest, path: String, run: RunIdentity, agent: [String: String] = [:]
    ) -> [String: String] {
        ChildEnvironment.make(
            appEnvironment: host.appEnvironment, path: path, lang: host.lang, run: run,
            overrides: request.environmentOverrides, agent: agent)
    }

    /// Arguments that already choose the Claude session: a resume, a
    /// continue, a fork or an explicit ID. `--session-id` would conflict.
    static func namesClaudeSession(_ arguments: [String]) -> Bool {
        let flags: Set<String> = ["--resume", "-r", "--continue", "-c", "--session-id", "--fork-session"]
        return arguments.contains { argument in
            flags.contains(argument) || argument.hasPrefix("--resume=") || argument.hasPrefix("--session-id=")
        }
    }

    /// The directory must exist and be searchable; the child would otherwise
    /// start somewhere else or not at all.
    public static func checkWorkingDirectory(_ path: String) throws(LaunchProblem) {
        var isDirectory: ObjCBool = false
        guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
            isDirectory.boolValue
        else { throw .workingDirectoryMissing(path: path) }
        guard access(path, X_OK | R_OK) == 0 else { throw .workingDirectoryNotAccessible(path: path) }
    }
}
