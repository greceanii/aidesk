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
/// the folder is shown (phase 17, SEC-01): the commands that read the work
/// tree run without the filters it defines (`repositoryFilterOverrides`).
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

    /// Runs `git <global options> <arguments>` in `directory`. A non-zero
    /// exit is returned, not thrown: some commands use it as an answer
    /// (`diff --no-index` exits 1 when the files differ).
    public func run(
        _ arguments: [String], in directory: String, timeout: Duration = .seconds(30), outputLimit: Int? = nil,
        input: ProcessInput? = nil
    ) async throws(GitProblem) -> GitOutput {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory), isDirectory.boolValue
        else { throw .folderMissing(directory) }
        observer?(arguments, directory)
        let command = arguments.first ?? ""
        var environment = environment
        if Self.commandsReadingTheWorkTree.contains(command) {
            // Not counted by the observer: it is a part of this command.
            environment.merge(try await repositoryFilterOverrides(in: directory)) { _, override in override }
        }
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
        let code: Int32
        switch result.termination {
        case .exited(let status): code = status
        case .signaled, .unknown: throw .failed(command: command, message: "ended by a signal")
        }
        return GitOutput(
            exitCode: code, output: result.output, errorOutput: result.errorOutput, truncated: result.outputTruncated)
    }

    /// The commands that hash work tree files, and so start a clean filter,
    /// when the folder is only being looked at. An action the user asked for
    /// (Switch, a new worktree) behaves as in a terminal.
    static let commandsReadingTheWorkTree: Set<String> = ["status", "diff"]

    /// The environment that turns off the filters `directory`'s own
    /// configuration defines. An error, not an empty answer, when it cannot
    /// be read: the command must not then run with them on.
    private func repositoryFilterOverrides(in directory: String) async throws(GitProblem) -> [String: String] {
        let result: ProcessRunResult
        do {
            result = try await ProcessRunner.run(
                executable, Self.globalOptions + ["config", "--list", "--show-scope", "-z"],
                workingDirectory: directory, environment: environment, timeout: .seconds(15), input: nil,
                outputLimit: nil)
        } catch {
            throw .launchFailed("\(error)")
        }
        guard !result.timedOut, case .exited(0) = result.termination else {
            let line = result.errorOutput.split(whereSeparator: \.isNewline).first.map(String.init) ?? "no answer"
            throw .failed(command: "config", message: line)
        }
        return Self.repositoryFilterOverrides(configList: result.output)
    }

    /// From `git config --list --show-scope -z`: a repository's or worktree's
    /// `filter.<driver>.*` goes back to the value of the user's or system's
    /// configuration, so `git-lfs` set up globally keeps working, or to
    /// nothing. Through `GIT_CONFIG_*`, which sits above the repository's
    /// file and, unlike `-c`, takes a driver named with `=`.
    static func repositoryFilterOverrides(configList: String) -> [String: String] {
        var trusted: [String: String] = [:]
        var local: Set<String> = []
        // `scope NUL key NEWLINE value NUL`, a key without a value has no newline.
        let fields = configList.split(separator: "\0", omittingEmptySubsequences: false)
        for index in stride(from: 0, to: fields.count - 1, by: 2) {
            let entry = fields[index + 1].split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            let key = String(entry[0])
            guard key.hasPrefix("filter."),
                ["clean", "smudge", "process", "required"].contains(key.split(separator: ".").last ?? "")
            else { continue }
            if ["local", "worktree"].contains(fields[index]) {
                local.insert(key)
            } else {
                trusted[key] = entry.count > 1 ? String(entry[1]) : "true"
            }
        }
        guard !local.isEmpty else { return [:] }
        var overrides = ["GIT_CONFIG_COUNT": String(local.count)]
        for (number, key) in local.sorted().enumerated() {
            overrides["GIT_CONFIG_KEY_\(number)"] = key
            overrides["GIT_CONFIG_VALUE_\(number)"] = trusted[key] ?? (key.hasSuffix(".required") ? "false" : "")
        }
        return overrides
    }

    /// Runs a command that must succeed and returns its output.
    func checked(
        _ arguments: [String], in directory: String, timeout: Duration = .seconds(30), outputLimit: Int? = nil
    ) async throws(GitProblem) -> GitOutput {
        let output = try await run(arguments, in: directory, timeout: timeout, outputLimit: outputLimit)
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
