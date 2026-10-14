import Foundation

/// Facts about the environment the app was started with, shown and logged at
/// launch.
///
/// They make a launch from Finder visible without a terminal: phase 00 saw
/// PATH `/usr/bin:/bin:/usr/sbin:/sbin`, no LANG and cwd `/` (00.11). Only
/// the variables in `shownVariables` are read; the rest of the environment is
/// only counted, because it may hold tokens (`AGENTS.md`, rule 9). Paths under
/// the home directory are shown from `~`, so the user name stays out of the
/// window and out of the system log.
public struct LaunchDiagnostics: Hashable, Sendable {
    public struct Item: Hashable, Sendable, Identifiable {
        public let name: String
        public let value: String

        public var id: String { name }

        public init(name: String, value: String) {
            self.name = name
            self.value = value
        }
    }

    /// Variables that hold no secrets and explain how CLIs will be found.
    public static let shownVariables = ["PATH", "SHELL", "LANG", "LC_ALL", "LC_CTYPE", "TERM", "TERM_PROGRAM"]

    public let items: [Item]

    /// - Parameters:
    ///   - loginShell: the shell from the user database, not from `SHELL`.
    ///   - homeDirectory: shown as `~` at the start of a path or of a PATH entry.
    ///   - extra: facts the caller knows, such as the app and engine versions.
    public init(
        environment: [String: String], loginShell: String?, loginShellIsExecutable: Bool, workingDirectory: String,
        homeDirectory: String? = nil, system: [Item] = [], extra: [Item] = []
    ) {
        let home = HomeAbbreviation(homeDirectory)
        var items = system
        items += extra
        let shell: String
        if let loginShell {
            let path = home.apply(to: loginShell)
            shell = loginShellIsExecutable ? path : "\(path) (not executable)"
        } else {
            shell = "not found"
        }
        items.append(Item(name: "login shell", value: shell))
        items.append(Item(name: "working directory", value: home.apply(to: workingDirectory)))
        for name in Self.shownVariables {
            items.append(Item(name: name, value: environment[name].map(home.apply(to:)) ?? "not set"))
        }
        let hidden = environment.keys.filter { !Self.shownVariables.contains($0) }.count
        items.append(Item(name: "other variables", value: "\(hidden) (not shown)"))
        self.items = items
    }

    /// The diagnostics of the current process.
    public static func current(extra: [Item] = []) -> LaunchDiagnostics {
        let loginShell = userDatabaseShell()
        return LaunchDiagnostics(
            environment: ProcessInfo.processInfo.environment,
            loginShell: loginShell,
            loginShellIsExecutable: loginShell.map(FileManager.default.isExecutableFile(atPath:)) ?? false,
            workingDirectory: FileManager.default.currentDirectoryPath,
            homeDirectory: FileManager.default.homeDirectoryForCurrentUser.path,
            system: [
                Item(name: "macOS", value: ProcessInfo.processInfo.operatingSystemVersionString),
                Item(name: "CPU architecture", value: cpuArchitecture),
            ],
            extra: extra)
    }

    private static var cpuArchitecture: String {
        #if arch(arm64)
            "arm64"
        #elseif arch(x86_64)
            "x86_64"
        #else
            "other"
        #endif
    }

    private static func userDatabaseShell() -> String? {
        guard let entry = getpwuid(getuid()), let shell = entry.pointee.pw_shell else { return nil }
        let path = String(cString: shell)
        return path.isEmpty ? nil : path
    }
}

/// Replaces the home directory with `~` in a path or in a colon-separated
/// list of paths such as PATH. Only whole leading components match:
/// `/Users/someoneelse` is not under `/Users/someone`.
private struct HomeAbbreviation {
    private let home: String?

    init(_ homeDirectory: String?) {
        var home = homeDirectory ?? ""
        while home.count > 1 && home.hasSuffix("/") {
            home.removeLast()
        }
        // A home of "/" would turn every path into one under "~".
        self.home = home.count > 1 ? home : nil
    }

    func apply(to value: String) -> String {
        guard let home else { return value }
        return value.split(separator: ":", omittingEmptySubsequences: false)
            .map { part in
                if part == home { return "~" }
                if part.hasPrefix(home + "/") { return "~" + part.dropFirst(home.count) }
                return String(part)
            }
            .joined(separator: ":")
    }
}
