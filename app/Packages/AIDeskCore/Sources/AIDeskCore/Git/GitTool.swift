import Foundation

/// Why a Git command gave no answer (phase 07).
public enum GitProblem: Error, Hashable, Sendable, CustomStringConvertible {
    /// No `git` executable was found.
    case gitNotFound
    /// The folder the command was to run in does not exist (or is not a folder).
    case folderMissing(String)
    /// The folder is not inside a Git work tree.
    case notARepository
    /// Git ran and refused; `message` is its first error line.
    case failed(command: String, message: String)
    case timedOut(command: String)
    case launchFailed(String)

    public var description: String {
        switch self {
        case .gitNotFound:
            "Git was not found (/opt/homebrew/bin/git, /usr/local/bin/git, or the Command Line Tools behind /usr/bin/git)."
        case .folderMissing(let path): "The folder \(path) does not exist."
        case .notARepository: "The folder is not in a Git repository."
        case .failed(let command, let message): "git \(command) failed: \(message)"
        case .timedOut(let command): "git \(command) did not finish in time."
        case .launchFailed(let reason): "Git could not start: \(reason)"
        }
    }
}

/// What one Git command printed.
public struct GitOutput: Sendable {
    public let exitCode: Int32
    public let output: String
    public let errorOutput: String
    /// The output was longer than the command's limit; `output` is its start.
    public let truncated: Bool

    /// Git's first error line, for a message.
    public var firstErrorLine: String {
        let line = errorOutput.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return line.hasPrefix("fatal: ") ? String(line.dropFirst(7)) : line
    }
}

/// The `git` executable and how AIDesk runs it (phase 07).
///
/// Agents work in the same repositories at the same time, so every command
/// runs without optional locks (`--no-optional-locks` and
/// `GIT_OPTIONAL_LOCKS=0`): a status never refreshes the index and never
/// takes `index.lock` from an agent's `git add` or `git commit`.
///
/// The command is an argument vector with the absolute path of `git`, never
/// a shell line. The environment is built here, not inherited: `GIT_DIR`,
/// `GIT_WORK_TREE`, `GIT_INDEX_FILE` and every other variable of the app's
/// own environment are left out, so a variable set where the app was
/// launched cannot point a command at another repository. Pathspecs are
/// literal (`*` in a file name is a file name), paths are printed as they
/// are (`core.quotepath=false`), there are no colours, pager, prompts or
/// filesystem monitor daemon.
///
/// A folder's own configuration is not trusted to run anything just because
/// the folder is shown (phase 17, SEC-01): unless the user chose the action
/// (`Purpose`), a command runs without the filters it defines
/// (`repositoryFilterOverrides`) and fetches nothing a partial clone lacks.
public struct GitTool: Sendable {
    public let executable: String
    public let environment: [String: String]
    /// Sees every command's arguments before it runs: the tests check that
    /// AIDesk never runs a command that changes the repository, and the
    /// measurements count the refreshes.
    public var observer: (@Sendable (_ arguments: [String], _ directory: String) -> Void)?

    /// Where `git` is looked for, in order: Homebrew (the newer Git the
    /// user's terminal usually finds first), then the system one.
    public static let candidates = ["/opt/homebrew/bin/git", "/usr/local/bin/git", systemStub]

    /// The system's `git` is a stub: it runs the Git of the Command Line
    /// Tools or Xcode, and without them only offers to install them.
    public static let systemStub = "/usr/bin/git"

    /// Options in front of every command.
    public static let globalOptions = [
        "--no-optional-locks", "--literal-pathspecs", "-c", "core.quotepath=false", "-c", "color.ui=false",
        "-c", "core.fsmonitor=false", "-c", "core.pager=cat",
    ]

    public init(executable: String, environment: [String: String]) {
        self.executable = executable
        self.environment = environment
    }

    /// The first executable candidate, with the environment for `home`.
    public static func locate(
        candidates: [String] = GitTool.candidates, home: String = NSHomeDirectory()
    ) -> GitTool? {
        let usable = { (path: String) in
            FileManager.default.isExecutableFile(atPath: path) && (path != systemStub || developerToolsHaveGit())
        }
        guard let path = candidates.first(where: usable) else { return nil }
        return GitTool(executable: path, environment: makeEnvironment(home: home))
    }

    /// The stub would find a Git: in the developer folder `xcode-select`
    /// chose, the Command Line Tools or Xcode. Files only, no process: a
    /// run of the stub without them shows the installer's dialog.
    static func developerToolsHaveGit() -> Bool {
        var folders = ["/Library/Developer/CommandLineTools", "/Applications/Xcode.app/Contents/Developer"]
        if let chosen = try? FileManager.default.destinationOfSymbolicLink(atPath: "/var/db/xcode_select_link") {
            folders.insert(chosen, at: 0)
        }
        return folders.contains { FileManager.default.isExecutableFile(atPath: $0 + "/usr/bin/git") }
    }

    /// The whole environment of a Git command. `HOME` lets Git read the
    /// user's own configuration (`~/.gitconfig`: identity, `safe.directory`);
    /// nothing else of the app's environment reaches it. `PATH` has
    /// Homebrew's folders: the filters and hooks Git starts (`git-lfs`, a
    /// `post-checkout` hook that runs `node`) are usually installed there.
    public static func makeEnvironment(home: String) -> [String: String] {
        [
            "PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin",
            "HOME": home,
            "LANG": "en_US.UTF-8",
            "LC_ALL": "en_US.UTF-8",
            "GIT_OPTIONAL_LOCKS": "0",
            "GIT_TERMINAL_PROMPT": "0",
            "GIT_PAGER": "cat",
            "PAGER": "cat",
            "GIT_ADVICE": "0",
        ]
    }

    /// Why a command runs. Looking is what nobody asked for by name and so
    /// is the default: a new command is protected unless it says otherwise.
    public enum Purpose: Sendable {
        /// The app shows something: nothing of the repository may run (SEC-01).
        case look
        /// The user chose this action (Switch, a new worktree): it behaves
        /// as in a terminal, with the repository's hooks and filters (SEC-04).
        case userAction
    }

    /// Runs `git <global options> <arguments>` in `directory`. A non-zero
    /// exit is returned, not thrown: some commands use it as an answer
    /// (`diff --no-index` exits 1 when the files differ).
    public func run(
        _ arguments: [String], in directory: String, timeout: Duration = .seconds(30), outputLimit: Int? = nil,
        input: ProcessInput? = nil, purpose: Purpose = .look
    ) async throws(GitProblem) -> GitOutput {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory), isDirectory.boolValue
        else { throw .folderMissing(directory) }
        observer?(arguments, directory)
        let command = arguments.first ?? ""
        var environment = environment
        if purpose == .look {
            // A blob a partial clone does not have would be fetched, through
            // the `core.sshCommand` or remote the repository's file names.
            // The app never fetches anyway.
            environment["GIT_NO_LAZY_FETCH"] = "1"
            if !Self.readsNoWorkTree(arguments) {
                let overrides = try await repositoryFilterOverrides(in: directory, for: command, timeout: timeout)
                environment.merge(overrides) { _, override in override }
            }
        }
        let result = try await launch(
            arguments, in: directory, environment: environment, timeout: timeout, input: input,
            outputLimit: outputLimit, reportedAs: command)
        return GitOutput(
            exitCode: try Self.exitCode(of: result, command: command), output: result.output,
            errorOutput: result.errorOutput, truncated: result.outputTruncated)
    }

    /// Starts Git and says, in one way for every command, why there is no answer.
    private func launch(
        _ arguments: [String], in directory: String, environment: [String: String], timeout: Duration,
        input: ProcessInput?, outputLimit: Int?, reportedAs command: String
    ) async throws(GitProblem) -> ProcessRunResult {
        let result: ProcessRunResult
        do {
            result = try await ProcessRunner.run(
                executable, Self.globalOptions + arguments, workingDirectory: directory, environment: environment,
                timeout: timeout, input: input, outputLimit: outputLimit)
        } catch {
            // The folder can disappear between the check and the start.
            if !FileManager.default.fileExists(atPath: directory) { throw .folderMissing(directory) }
            throw .launchFailed("\(error)")
        }
        if result.timedOut { throw .timedOut(command: command) }
        return result
    }

    private static func exitCode(of result: ProcessRunResult, command: String) throws(GitProblem) -> Int32 {
        switch result.termination {
        case .exited(let status): return status
        case .signaled, .unknown: throw .failed(command: command, message: "ended by a signal")
        }
    }

    /// The commands that cannot start a clean filter because they never hash a
    /// work tree file, so they need no look at the configuration first. Every
    /// other command gets the protection: forgetting one here costs a process,
    /// not a repository's code running. Only options count: `--cached` after
    /// `--` is a file of that name.
    static func readsNoWorkTree(_ arguments: [String]) -> Bool {
        switch arguments.first {
        case "--version", "rev-parse", "cat-file", "for-each-ref", "reflog", "check-ref-format": true
        case "worktree": arguments.dropFirst().first == "list"
        case "diff": arguments.prefix { $0 != "--" }.contains("--cached")
        default: false
        }
    }

    /// More than any configuration of a person has; Git's environment could
    /// not hold the overrides of a larger one anyway.
    static let configListLimit = 1024 * 1024

    /// The environment that turns off the filters `directory`'s own
    /// configuration defines. An error, not an empty answer, when it cannot
    /// be read whole: the command must not then run with them on.
    private func repositoryFilterOverrides(
        in directory: String, for command: String, timeout: Duration
    ) async throws(GitProblem) -> [String: String] {
        let arguments = ["config", "--list", "--show-scope", "-z"]
        // Counted: a process the measurements of Git's work must see.
        observer?(arguments, directory)
        let result = try await launch(
            arguments, in: directory, environment: environment, timeout: min(timeout, .seconds(15)), input: nil,
            outputLimit: Self.configListLimit, reportedAs: command)
        let code = try Self.exitCode(of: result, command: command)
        guard code == 0 else {
            let answer = GitOutput(exitCode: code, output: "", errorOutput: result.errorOutput, truncated: false)
            throw .failed(command: command, message: answer.firstErrorLine)
        }
        guard !result.outputTruncated else {
            throw .failed(command: command, message: "The repository's configuration is too large to read safely.")
        }
        return try Self.repositoryFilterOverrides(configList: result.outputBytes, for: command)
    }

    /// From `git config --list --show-scope -z`: a repository's or worktree's
    /// `filter.<driver>.*` goes back to the value of the user's or system's
    /// configuration, so `git-lfs` set up globally keeps working, or to
    /// nothing. Through `GIT_CONFIG_*`, which sits above the repository's
    /// file and, unlike `-c`, takes a driver named with `=`.
    ///
    /// All of it is compared as bytes, as Git does. A Swift `String` compares
    /// by what a reader sees: `café` in its two Unicode spellings is one
    /// string and two Git drivers, and a combining mark after the `.` of
    /// `filter.` hides the prefix. A name that is not UTF-8 cannot go into the
    /// environment as it is, so it is an error and the command does not run.
    static func repositoryFilterOverrides(configList: Data, for command: String) throws(GitProblem) -> [String: String]
    {
        let malformed = GitProblem.failed(command: command, message: "Git's configuration list could not be read.")
        // `scope NUL key NEWLINE value NUL`, a key without a value has no
        // newline. So the last field, after the last NUL, is empty.
        let fields = configList.split(separator: 0, omittingEmptySubsequences: false).map { [UInt8]($0) }
        guard fields.count % 2 == 1, fields.last?.isEmpty == true else { throw malformed }
        var trusted: [[UInt8]: [UInt8]] = [:]
        var local: Set<[UInt8]> = []
        for index in stride(from: 0, to: fields.count - 1, by: 2) {
            let entry = fields[index + 1].split(separator: 10, maxSplits: 1, omittingEmptySubsequences: false)
            let key = [UInt8](entry[0])
            guard isFilterSetting(key) else { continue }
            if trustedScopes.contains(fields[index]) {
                trusted[key] = entry.count > 1 ? [UInt8](entry[1]) : Array("true".utf8)
            } else {
                local.insert(key)
            }
        }
        guard !local.isEmpty else { return [:] }
        var overrides = ["GIT_CONFIG_COUNT": String(local.count)]
        let required = Array(".required".utf8)
        for (number, key) in local.sorted(by: { $0.lexicographicallyPrecedes($1) }).enumerated() {
            let value = trusted[key] ?? (key.suffix(required.count) == required[...] ? Array("false".utf8) : [])
            guard let name = String(validating: key, as: UTF8.self),
                let text = String(validating: value, as: UTF8.self)
            else {
                throw .failed(
                    command: command, message: "A filter in the repository's configuration is not named in UTF-8.")
            }
            overrides["GIT_CONFIG_KEY_\(number)"] = name
            overrides["GIT_CONFIG_VALUE_\(number)"] = text
        }
        return overrides
    }

    private static let trustedScopes = [Array("system".utf8), Array("global".utf8)]
    private static let filterVariables = ["clean", "smudge", "process", "required"].map { Array($0.utf8) }

    /// `filter.<driver>.<variable>`. Git writes the section and the variable
    /// in lower case; the driver, between them, may hold any byte, dots too.
    private static func isFilterSetting(_ key: [UInt8]) -> Bool {
        let section = Array("filter.".utf8)
        guard key.starts(with: section), let dot = key.lastIndex(of: 46), dot >= section.count else { return false }
        return filterVariables.contains(Array(key[(dot + 1)...]))
    }

    /// Runs a command that must succeed and returns its output.
    func checked(
        _ arguments: [String], in directory: String, timeout: Duration = .seconds(30), outputLimit: Int? = nil,
        purpose: Purpose = .look
    ) async throws(GitProblem) -> GitOutput {
        let output = try await run(
            arguments, in: directory, timeout: timeout, outputLimit: outputLimit, purpose: purpose)
        guard output.exitCode == 0 else {
            if output.errorOutput.contains("not a git repository") { throw .notARepository }
            throw .failed(command: arguments.first ?? "", message: output.firstErrorLine)
        }
        return output
    }

    /// "git version 2.52.0" → "2.52.0".
    public func version() async -> String? {
        guard let output = try? await run(["--version"], in: "/", timeout: .seconds(10)), output.exitCode == 0
        else { return nil }
        return output.output.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "git version ", with: "")
    }
}
