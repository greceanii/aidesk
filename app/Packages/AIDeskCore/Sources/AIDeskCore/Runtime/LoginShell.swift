import Darwin
import Foundation

/// The user's login shell, from the user database.
///
/// Not from `SHELL`: a launch from a terminal passes that terminal's value,
/// and a launch from Finder has only what launchd set (phase 00, 00.11).
public struct LoginShell: Hashable, Sendable {
    public let path: String

    public init(path: String) {
        self.path = path
    }

    public static func current() -> LoginShell? {
        guard let entry = getpwuid(getuid()), let shell = entry.pointee.pw_shell else { return nil }
        let path = String(cString: shell)
        return path.isEmpty ? nil : LoginShell(path: path)
    }

    /// The shell that starts a CLI: `<shell> -l -c '<script>' <name> <directory> <PATH> <cli> <args…>`.
    /// zsh, bash and sh treat this the same way: login startup files, then the
    /// CLI replaces the shell, so the shell PID is the CLI PID. Other login
    /// shells (fish, nushell) quote differently, so they use `/bin/zsh`.
    public var commandWrapper: String {
        let name = (path as NSString).lastPathComponent
        let compatible = ["zsh", "bash", "sh", "ksh", "dash"].contains(name)
        return compatible && FileManager.default.isExecutableFile(atPath: path) ? path : "/bin/zsh"
    }

    /// What the wrapper does after the login startup files, before the CLI
    /// replaces it:
    /// - goes to the session directory again: a startup file may `cd`, and a
    ///   directory removed since the launch was resolved ends the launch with
    ///   the shell's error instead of starting the CLI somewhere else;
    /// - sets PATH back to the probed one. The login startup files run again
    ///   here, and `/etc/zprofile` runs `path_helper`, which moves the system
    ///   directories in front of the user's; `.zshrc`, which would put them
    ///   back, is not read by a non-interactive shell.
    public static let wrapperScript = #"cd -- "$1" && export PATH="$2" && shift 2 && exec "$@""#

    /// Arguments of `commandWrapper` that run `command` with `arguments` in
    /// `directory` with `path`, each a separate word (`CLI-INTEGRATION.md`,
    /// item 5: no string concatenation).
    public func wrapperArguments(running command: String, _ arguments: [String], in directory: String, path: String)
        -> [String]
    {
        let name = (commandWrapper as NSString).lastPathComponent
        return ["-l", "-c", Self.wrapperScript, name, directory, path, command] + arguments
    }
}

/// Where PATH for sessions comes from.
public protocol LoginShellPathSource: Sendable {
    /// PATH as the user's interactive login shell sets it.
    func loginPath() async throws(LaunchProblem) -> String
}

/// Reads PATH once from the user's interactive login shell and keeps it
/// (phase 02.3).
///
/// An app started from Finder has PATH `/usr/bin:/bin:/usr/sbin:/sbin`;
/// `codex` (Homebrew) appears only after `.zprofile` and `claude`
/// (`~/.local/bin`) only after `.zshrc`, so the probe runs `<shell> -l -i -c`
/// (about 1.5 s on the target Mac, phase 00 00.11). It runs once per app
/// launch, not on every session, and again only after `forget()`.
public actor LoginShellPathProbe: LoginShellPathSource {
    public struct Result: Hashable, Sendable {
        public let path: String
        public let duration: Duration
    }

    private let shell: String
    private let environment: [String: String]
    private let timeout: Duration
    private var cached: Result?
    /// The probe callers wait for; `forget()` drops it, so a probe started
    /// before a refresh is neither joined nor cached after it.
    private var inFlight: Task<Result, any Error>?

    /// - Parameter environment: what the probe shell gets; the same variables
    ///   a session gets, so startup files see the same TERM and LANG.
    public init(shell: String, environment: [String: String], timeout: Duration = .seconds(10)) {
        self.shell = shell
        self.environment = environment
        self.timeout = timeout
    }

    public func loginPath() async throws(LaunchProblem) -> String {
        try await probe().path
    }

    /// The cached result, probing on the first call; concurrent callers share one probe.
    public func probe() async throws(LaunchProblem) -> Result {
        if let cached { return cached }
        let task: Task<Result, any Error>
        if let inFlight {
            task = inFlight
        } else {
            let (shell, environment, timeout) = (shell, environment, timeout)
            task = Task { try await Self.run(shell: shell, environment: environment, timeout: timeout) }
            inFlight = task
        }
        do {
            let result = try await task.value
            // Only the current probe settles the state: after `forget()`, or
            // once a newer probe started, this result is out of date.
            if inFlight == task {
                cached = result
                inFlight = nil
            }
            return result
        } catch {
            if inFlight == task { inFlight = nil }
            if let problem = error as? LaunchProblem { throw problem }
            throw .shellEnvironmentUnavailable(reason: "\(error)")
        }
    }

    /// Drops the cached PATH and any probe in progress: the next session
    /// probes again (a refresh after the user changed the startup files).
    public func forget() {
        cached = nil
        inFlight = nil
    }

    static let marker = "__AIDESK_PATH__="

    private static func run(shell: String, environment: [String: String], timeout: Duration) async throws -> Result {
        // Startup files may print anything; the marker line is the answer.
        let script = "printf '\\n\(marker)%s\\n' \"$PATH\""
        let clock = ContinuousClock()
        let start = clock.now
        let result = try await ProcessRunner.run(
            shell, ["-l", "-i", "-c", script], workingDirectory: NSHomeDirectory(), environment: environment,
            timeout: timeout)
        let duration = clock.now - start
        if result.timedOut {
            throw LaunchProblem.shellEnvironmentUnavailable(
                reason: "\(shell) -l -i did not finish within \(timeout); check the shell startup files")
        }
        let line = result.output.split(separator: "\n").last { $0.hasPrefix(marker) }
        guard let line else {
            throw LaunchProblem.shellEnvironmentUnavailable(reason: "\(shell) -l -i did not report PATH")
        }
        let path = String(line.dropFirst(marker.count))
        guard !path.isEmpty else {
            throw LaunchProblem.shellEnvironmentUnavailable(reason: "\(shell) -l -i reported an empty PATH")
        }
        return Result(path: path, duration: duration)
    }
}

/// Finds a CLI by absolute path (phase 02.3).
public enum ExecutableLocator {
    /// Searches the PATH directories, then `extraDirectories`, for an
    /// executable file named `name`. Symlinks are kept as they are, so an
    /// updated CLI behind `~/.local/bin/claude` is found next time too.
    public static func locate(
        _ name: String, for provider: SessionProvider, path: String, extraDirectories: [String]
    ) throws(LaunchProblem) -> String {
        var directories: [String] = []
        for directory in path.split(separator: ":").map(String.init) + extraDirectories
        where directory.hasPrefix("/") && !directories.contains(directory) {
            directories.append(directory)
        }
        var notExecutable: String?
        for directory in directories {
            let candidate = (directory as NSString).appendingPathComponent(name)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: candidate, isDirectory: &isDirectory), !isDirectory.boolValue
            else { continue }
            if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
            notExecutable = notExecutable ?? candidate
        }
        if let notExecutable { throw .notExecutable(path: notExecutable) }
        throw .executableNotFound(provider, searchedDirectories: directories)
    }
}
