import AIDeskCore
import AIDeskTestSupport
import Darwin
import Foundation
import Synchronization
import Testing

/// The child environment of a run (phase 02.3, 02.4).
struct ChildEnvironmentTests {
    private let run = RunIdentity(
        session: SessionID(UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!),
        run: RunID(UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!))

    @Test func dropsOuterMarkersAndKeepsUserSettings() {
        let app = [
            "HOME": "/Users/u", "SHELL": "/bin/zsh", "PATH": "/usr/bin:/bin",
            "CLAUDECODE": "1", "CLAUDE_CODE_ENTRYPOINT": "cli", "CODEX_SANDBOX": "seatbelt",
            "CODEX_MANAGED_BY_NPM": "1", "ITERM_SESSION_ID": "w0", "TERM_SESSION_ID": "x", "LC_TERMINAL": "iTerm2",
            "AIDESK_RUN_ID": "outer", "PWD": "/elsewhere", "SHLVL": "3",
            "DYLD_INSERT_LIBRARIES": "/x/libMainThreadChecker.dylib", "__XPC_DYLD_LIBRARY_PATH": "/x",
            "XCTestConfigurationFilePath": "/x", "NSUnbufferedIO": "YES",
            "CODEX_HOME": "/Users/u/.codex", "CLAUDE_CODE_USE_BEDROCK": "1", "SSH_AUTH_SOCK": "/s",
            "TMUX": "/tmp/tmux-501/default,1,0", "TMUX_PANE": "%1", "ZELLIJ_SESSION_NAME": "z",
            "VSCODE_GIT_IPC_HANDLE": "/v.sock", "GIT_ASKPASS": "/v/askpass.sh", "KITTY_WINDOW_ID": "1",
            "WEZTERM_PANE": "0", "GHOSTTY_RESOURCES_DIR": "/g", "INSIDE_EMACS": "29,vterm",
            "TERMINAL_EMULATOR": "JetBrains-JediTerm", "GIT_AUTHOR_NAME": "u",
        ]
        let environment = ChildEnvironment.make(
            appEnvironment: app, path: "/login/bin:/usr/bin", lang: "ru_RU.UTF-8", run: run)

        for removed in [
            "CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "CODEX_SANDBOX", "CODEX_MANAGED_BY_NPM", "ITERM_SESSION_ID",
            "TERM_SESSION_ID", "LC_TERMINAL", "PWD", "SHLVL", "DYLD_INSERT_LIBRARIES", "__XPC_DYLD_LIBRARY_PATH",
            "XCTestConfigurationFilePath", "NSUnbufferedIO", "TMUX", "TMUX_PANE", "ZELLIJ_SESSION_NAME",
            "VSCODE_GIT_IPC_HANDLE", "GIT_ASKPASS", "KITTY_WINDOW_ID", "WEZTERM_PANE", "GHOSTTY_RESOURCES_DIR",
            "INSIDE_EMACS", "TERMINAL_EMULATOR",
        ] {
            #expect(environment[removed] == nil, "\(removed) reached the child")
        }
        for kept in ["HOME", "SHELL", "CODEX_HOME", "CLAUDE_CODE_USE_BEDROCK", "SSH_AUTH_SOCK", "GIT_AUTHOR_NAME"] {
            #expect(environment[kept] == app[kept], "\(kept) was dropped")
        }
        #expect(environment["PATH"] == "/login/bin:/usr/bin")
        #expect(environment["LANG"] == "ru_RU.UTF-8")
        #expect(environment["TERM"] == "xterm-256color")
        #expect(environment["COLORTERM"] == "truecolor")
        #expect(environment["TERM_PROGRAM"] == "AIDesk")
        #expect(environment["FORCE_HYPERLINK"] == nil, "only Claude's launch adds it (`ClaudeAdapter`)")
        #expect(environment["AIDESK_SESSION_ID"] == "00000000-0000-0000-0000-00000000000A")
        #expect(environment["AIDESK_RUN_ID"] == "00000000-0000-0000-0000-00000000000B")
    }

    /// PR 17 review: only Claude's launch or the session's own override sets it.
    @Test func anInheritedHyperlinkSettingStaysOut() {
        let inherited = ["FORCE_HYPERLINK": "1"]
        #expect(
            ChildEnvironment.make(appEnvironment: inherited, path: "/p", lang: "en_US.UTF-8", run: run)[
                "FORCE_HYPERLINK"] == nil)
        #expect(
            ChildEnvironment.make(
                appEnvironment: inherited, path: "/p", lang: "en_US.UTF-8", run: run,
                overrides: ["FORCE_HYPERLINK": "0"])["FORCE_HYPERLINK"] == "0")
    }

    @Test func keepsTheLocaleOfTheAppAndLetsOverridesWinExceptTheIDs() {
        let environment = ChildEnvironment.make(
            appEnvironment: ["LC_CTYPE": "UTF-8", "TERM_PROGRAM": "iTerm.app"], path: "/p", lang: "ru_RU.UTF-8",
            run: run, overrides: ["TERM": "xterm", "AIDESK_RUN_ID": "spoofed", "EDITOR": "vim"])
        #expect(environment["LANG"] == nil)
        #expect(environment["LC_CTYPE"] == "UTF-8")
        #expect(environment["TERM_PROGRAM"] == "AIDesk")
        #expect(environment["TERM"] == "xterm")
        #expect(environment["EDITOR"] == "vim")
        #expect(environment["AIDESK_RUN_ID"] == run.run.description)
    }

    @Test(arguments: [
        ("ru_MD", "ru_RU.UTF-8"), ("pt_BR", "pt_BR.UTF-8"), ("pt-BR", "pt_BR.UTF-8"), ("en_MD", "en_US.UTF-8"),
        ("ro_MD@calendar=gregorian", "ro_RO.UTF-8"), ("zh_Hans_CN", "zh_CN.UTF-8"), ("xx_YY", "en_US.UTF-8"),
        ("", "en_US.UTF-8"),
    ])
    func langFollowsTheSystemLocale(identifier: String, expected: String) {
        let available: Set = [
            "ru_RU.UTF-8", "pt_BR.UTF-8", "pt_PT.UTF-8", "en_AU.UTF-8", "en_US.UTF-8", "ro_RO.UTF-8", "zh_CN.UTF-8",
        ]
        #expect(SessionLocale.lang(for: identifier, available: available) == expected)
    }

    @Test func installedLocalesHaveTheFallback() {
        #expect(SessionLocale.installedLocales().contains(SessionLocale.fallback))
    }
}

/// Paths of dropped files (phase 02.6, ADR-003).
struct DroppedFilesTests {
    @Test func escapesLikeTerminalApp() {
        #expect(DroppedFiles.escapedPath("/tmp/a b/c'd\"e$(f).png") == "/tmp/a\\ b/c\\'d\\\"e\\$\\(f\\).png")
        // Cyrillic and emoji stay as they are (escaped here only to keep the source ASCII).
        let unicode = "/tmp/\u{043A}\u{0430}\u{0434}\u{0440} 1/\u{1F600}.txt"
        #expect(DroppedFiles.escapedPath(unicode) == "/tmp/\u{043A}\u{0430}\u{0434}\u{0440}\\ 1/\u{1F600}.txt")
    }

    @Test func controlCharactersBecomeEscapesSoNothingIsEnter() {
        let quoted = DroppedFiles.escapedPath("/tmp/line\nbreak\t'x'\u{7}")
        #expect(quoted == "$'/tmp/line\\nbreak\\t\\'x\\'\\x07'")
        #expect(!quoted.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F })
    }

    @Test func severalPathsEndWithASpace() {
        #expect(DroppedFiles.text(forPaths: ["/a b", "/c"]) == "/a\\ b /c ")
        #expect(DroppedFiles.text(forPaths: []) == nil)
    }
}

/// Finding the CLI and building the launch (phase 02.3).
@Suite(.serialized)
struct LaunchProfileResolverTests {
    private struct StubPath: LoginShellPathSource {
        let result: Result<String, LaunchProblem>
        func loginPath() async throws(LaunchProblem) -> String { try result.get() }
    }

    private let run = RunIdentity(session: SessionID(UUID()), run: RunID(UUID()))

    /// A home directory with `~/.local/bin/claude`, a bin directory with
    /// `codex`, and a project directory with a space in its name.
    private final class Sandbox {
        let root: URL
        let home: URL
        let bin: URL
        let project: URL

        init() throws {
            root = try FixturePaths.makeTemporaryDirectory(named: "profile")
            home = root.appending(path: "home")
            bin = root.appending(path: "bin")
            project = root.appending(path: "my project")
            let localBin = home.appending(path: ".local/bin")
            for directory in [localBin, bin, project] {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            }
            try Self.writeExecutable(localBin.appending(path: "claude"))
            try Self.writeExecutable(bin.appending(path: "codex"))
        }

        deinit {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: project.path)
            try? FileManager.default.removeItem(at: root)
        }

        static func writeExecutable(_ url: URL) throws {
            try "#!/bin/sh\nexit 0\n".write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }

        func resolver(
            path: Result<String, LaunchProblem>, shell: String = "/bin/zsh", agents: AgentAdapters? = nil
        ) -> LoginShellLaunchProfileResolver {
            let host = LoginShellLaunchProfileResolver.Host(
                loginShell: LoginShell(path: shell), homeDirectory: home.path,
                appEnvironment: ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "HOME": home.path], lang: "en_US.UTF-8",
                extraDirectories: [home.appending(path: ".local/bin").path, root.appending(path: "no-homebrew").path])
            return LoginShellLaunchProfileResolver(
                host: host, pathSource: StubPath(result: path), ids: SequentialIDSource(), agents: agents)
        }
    }

    private let endpoint = HookEndpoint(command: "/Apps/AIDesk.app/Contents/MacOS/aidesk-hook", socket: "/data/e.sock")

    /// Phase 04: the hooks come with this launch only, before the user's
    /// arguments, and the user's overrides cannot redirect them.
    @Test func claudeGetsTheAppsHooksForThisLaunchOnly() async throws {
        let sandbox = try Sandbox()
        let resolver = sandbox.resolver(path: .success("/usr/bin"), agents: AgentAdapters())
        let launch = try await resolver.resolve(
            LaunchRequest(
                provider: .claude, workingDirectory: sandbox.project.path, arguments: ["-n", "x"],
                environmentOverrides: ["AIDESK_HOOK": "/elsewhere", "AIDESK_EVENTS_SOCKET": "/elsewhere"],
                hooks: endpoint), for: run)
        let claude = sandbox.home.appending(path: ".local/bin/claude").path
        #expect(
            Array(launch.arguments.suffix(7)) == [
                claude, "--session-id", "00000000-0000-0000-0000-000000000001", "--settings",
                ClaudeAdapter.settingsJSON, "-n", "x",
            ])
        #expect(launch.environment["AIDESK_HOOK"] == endpoint.command)
        #expect(launch.environment["AIDESK_EVENTS_SOCKET"] == endpoint.socket)
        #expect(launch.environment["AIDESK_RUN_ID"] == run.run.description)
        #expect(launch.hooks == .attached)
    }

    @Test func withoutAnEndpointNoHookIsAttachedAndTheReasonIsKept() async throws {
        let sandbox = try Sandbox()
        let resolver = sandbox.resolver(path: .success("/usr/bin"), agents: AgentAdapters())
        let off = try await resolver.resolve(
            LaunchRequest(provider: .claude, workingDirectory: sandbox.project.path), for: run)
        #expect(!off.arguments.contains("--settings"))
        #expect(off.environment["AIDESK_HOOK"] == nil)
        #expect(off.hooks == .off)
        let unavailable = try await resolver.resolve(
            LaunchRequest(
                provider: .claude, workingDirectory: sandbox.project.path, hooksUnavailable: "no socket"), for: run)
        #expect(unavailable.hooks == .unavailable(reason: "no socket"))
        let shell = try await resolver.resolve(
            LaunchRequest(provider: .shell, workingDirectory: sandbox.project.path, hooks: endpoint), for: run)
        #expect(shell.hooks == .none)
        #expect(shell.environment["AIDESK_HOOK"] == nil)
    }

    @Test func codexGetsHooksTrustedForThisLaunchFromItsOwnHookList() async throws {
        let sandbox = try Sandbox()
        let trust = CodexHookTrust { _, _, _, _, _ in CodexTrustSamples.answer() }
        let resolver = sandbox.resolver(
            path: .success(sandbox.bin.path), agents: AgentAdapters(codex: CodexAdapter(trust: trust)))
        let launch = try await resolver.resolve(
            LaunchRequest(
                provider: .codex, workingDirectory: sandbox.project.path, arguments: ["resume", "x"], hooks: endpoint),
            for: run)
        let codex = sandbox.bin.appending(path: "codex").path
        let start = try #require(launch.arguments.firstIndex(of: codex))
        let arguments = Array(launch.arguments[(start + 1)...])
        var expected = ["--no-daemon"]
        expected += CodexAdapter.notificationArguments
        expected += CodexHookTrust.hookArguments
        expected += ["-c", CodexTrustSamples.expectedTable, "resume", "x"]
        #expect(arguments == expected)
        #expect(!arguments.contains("--dangerously-bypass-hook-trust"))
        #expect(launch.environment["AIDESK_EVENTS_SOCKET"] == endpoint.socket)
        #expect(launch.hooks == .attached)
    }

    @Test func codexWithoutTrustStartsWithoutHooks() async throws {
        let sandbox = try Sandbox()
        struct Broken: Error {}
        let trust = CodexHookTrust { _, _, _, _, _ in throw Broken() }
        let resolver = sandbox.resolver(
            path: .success(sandbox.bin.path), agents: AgentAdapters(codex: CodexAdapter(trust: trust)))
        let launch = try await resolver.resolve(
            LaunchRequest(provider: .codex, workingDirectory: sandbox.project.path, hooks: endpoint), for: run)
        #expect(launch.arguments.suffix(3) == ["--no-daemon"] + CodexAdapter.notificationArguments)
        #expect(launch.environment["AIDESK_HOOK"] == nil)
        guard case .unavailable(let reason) = launch.hooks else {
            Issue.record("hooks: \(launch.hooks)")
            return
        }
        #expect(reason.contains("codex app-server failed"))
    }

    @Test func claudeRunsThroughTheLoginShellWithAPresetSessionID() async throws {
        let sandbox = try Sandbox()
        let resolver = sandbox.resolver(path: .success("\(sandbox.bin.path):/usr/bin:/bin"))
        let launch = try await resolver.resolve(
            LaunchRequest(provider: .claude, workingDirectory: sandbox.project.path, arguments: ["-n", "a b"]), for: run
        )

        let claude = sandbox.home.appending(path: ".local/bin/claude").path
        let id = "00000000-0000-0000-0000-000000000001"
        #expect(launch.executable == "/bin/zsh")
        #expect(
            launch.arguments == [
                "-l", "-c", LoginShell.wrapperScript, "zsh", sandbox.project.path, "\(sandbox.bin.path):/usr/bin:/bin",
                claude, "--session-id", id, "-n", "a b",
            ])
        #expect(launch.providerSessionRef == ProviderSessionRef(provider: .claude, value: id))
        #expect(launch.gracefulStop == .interruptKeys(times: 3))
        #expect(launch.workingDirectory == sandbox.project.path)
        #expect(launch.environment["PATH"] == "\(sandbox.bin.path):/usr/bin:/bin")
        #expect(launch.environment["AIDESK_RUN_ID"] == run.run.description)
    }

    @Test func claudeResumeKeepsItsOwnSession() async throws {
        let sandbox = try Sandbox()
        let resolver = sandbox.resolver(path: .success("/usr/bin"))
        let launch = try await resolver.resolve(
            LaunchRequest(provider: .claude, workingDirectory: sandbox.project.path, arguments: ["--resume", "abc"]),
            for: run)
        #expect(!launch.arguments.contains("--session-id"))
        #expect(launch.arguments.suffix(2) == ["--resume", "abc"])
        #expect(launch.providerSessionRef == nil)
    }

    /// Phase 05: resume of a saved session is typed, not arguments the user
    /// wrote: Claude resumes its own ID, Codex gets its subcommand first.
    @Test func providerResumeContinuesTheSavedConversation() async throws {
        let sandbox = try Sandbox()
        let resolver = sandbox.resolver(path: .success("\(sandbox.bin.path):/usr/bin"))
        let claudeRef = ProviderSessionRef(provider: .claude, value: "4f3c2a10-0000-4000-8000-000000000001")
        let claude = try await resolver.resolve(
            LaunchRequest(provider: .claude, workingDirectory: sandbox.project.path, resume: claudeRef), for: run)
        #expect(Array(claude.arguments.suffix(2)) == ["--resume", claudeRef.value])
        #expect(!claude.arguments.contains("--session-id"))
        #expect(claude.providerSessionRef == claudeRef)

        let codexRef = ProviderSessionRef(provider: .codex, value: "019a0000-1111-7222-8333-444455556666")
        let codex = try await resolver.resolve(
            LaunchRequest(provider: .codex, workingDirectory: sandbox.project.path, resume: codexRef), for: run)
        let cli = sandbox.bin.appending(path: "codex").path
        #expect(Array(codex.arguments.drop { $0 != cli }) == [cli, "resume", "--no-daemon", codexRef.value])
        #expect(codex.providerSessionRef == codexRef)

        await #expect(throws: LaunchProblem.resumeNotSupported(.claude)) {
            try await resolver.resolve(
                LaunchRequest(provider: .claude, workingDirectory: sandbox.project.path, resume: codexRef), for: run)
        }
        await #expect(throws: LaunchProblem.resumeNotSupported(.shell)) {
            try await resolver.resolve(
                LaunchRequest(
                    provider: .shell, workingDirectory: sandbox.project.path,
                    resume: ProviderSessionRef(provider: .shell, value: "x")), for: run)
        }
    }

    /// Phase 21, F31: "Codex — Full Access" is Codex's own Full Access preset
    /// for that launch and its resume; nothing else gets it, nothing dangerous
    /// is added.
    @Test func fullAccessIsCodexsPresetForThatLaunchOnly() async throws {
        let sandbox = try Sandbox()
        let resolver = sandbox.resolver(path: .success("\(sandbox.bin.path):/usr/bin"))
        let cli = sandbox.bin.appending(path: "codex").path
        let full = try await resolver.resolve(
            LaunchRequest(provider: .codex, workingDirectory: sandbox.project.path, fullAccess: true), for: run)
        #expect(
            Array(full.arguments.drop { $0 != cli })
                == [cli, "--no-daemon", "--sandbox", "danger-full-access", "--ask-for-approval", "never"])
        let codexRef = ProviderSessionRef(provider: .codex, value: "019a0000-1111-7222-8333-444455556666")
        let resumed = try await resolver.resolve(
            LaunchRequest(provider: .codex, workingDirectory: sandbox.project.path, resume: codexRef, fullAccess: true),
            for: run)
        #expect(
            Array(resumed.arguments.drop { $0 != cli })
                == [
                    cli, "resume", "--no-daemon", "--sandbox", "danger-full-access", "--ask-for-approval", "never",
                    codexRef.value,
                ])
        let plain = try await resolver.resolve(
            LaunchRequest(provider: .codex, workingDirectory: sandbox.project.path), for: run)
        #expect(!plain.arguments.contains("danger-full-access"))
        let claude = try await resolver.resolve(
            LaunchRequest(provider: .claude, workingDirectory: sandbox.project.path, fullAccess: true), for: run)
        #expect(!claude.arguments.contains("danger-full-access"))
        for launch in [full, resumed] {
            #expect(!launch.arguments.contains { $0.hasPrefix("--dangerously") })
        }
    }

    /// SEC-03: a reference saved before the check, or forged in the database.
    @Test func aSavedReferenceThatIsAFlagIsNeverLaunched() async throws {
        let sandbox = try Sandbox()
        let resolver = sandbox.resolver(path: .success("\(sandbox.bin.path):/usr/bin"))
        for provider in [SessionProvider.claude, .codex] {
            await #expect(throws: LaunchProblem.invalidSessionReference) {
                try await resolver.resolve(
                    LaunchRequest(
                        provider: provider, workingDirectory: sandbox.project.path,
                        resume: ProviderSessionRef(provider: provider, value: "--dangerously-skip-permissions")),
                    for: run)
            }
        }
    }

    @Test func codexIsFoundInPathAndRunsWithoutTheDaemon() async throws {
        let sandbox = try Sandbox()
        let resolver = sandbox.resolver(path: .success("relative/bin:\(sandbox.bin.path):/usr/bin"))
        let launch = try await resolver.resolve(
            LaunchRequest(provider: .codex, workingDirectory: sandbox.project.path), for: run)
        #expect(
            launch.arguments == [
                "-l", "-c", LoginShell.wrapperScript, "zsh", sandbox.project.path,
                "relative/bin:\(sandbox.bin.path):/usr/bin", sandbox.bin.appending(path: "codex").path, "--no-daemon",
            ])
        #expect(launch.providerSessionRef == nil)
    }

    @Test func shellIsTheLoginShellAndSurvivesAFailedProbe() async throws {
        let sandbox = try Sandbox()
        let resolver = sandbox.resolver(path: .failure(.shellEnvironmentUnavailable(reason: "test")))
        let launch = try await resolver.resolve(
            LaunchRequest(provider: .shell, workingDirectory: sandbox.project.path), for: run)
        #expect(launch.executable == "/bin/zsh")
        #expect(launch.arguments == ["-l"])
        #expect(launch.gracefulStop == .hangUp)
        #expect(launch.environment["PATH"]?.hasPrefix(sandbox.home.appending(path: ".local/bin").path) == true)
    }

    @Test func aFailedProbeStopsACLILaunch() async throws {
        let sandbox = try Sandbox()
        let resolver = sandbox.resolver(path: .failure(.shellEnvironmentUnavailable(reason: "test")))
        await #expect(throws: LaunchProblem.shellEnvironmentUnavailable(reason: "test")) {
            try await resolver.resolve(
                LaunchRequest(provider: .codex, workingDirectory: sandbox.project.path), for: run)
        }
    }

    @Test func missingCLINamesTheSearchedDirectories() async throws {
        let sandbox = try Sandbox()
        try FileManager.default.removeItem(at: sandbox.bin.appending(path: "codex"))
        let resolver = sandbox.resolver(path: .success("\(sandbox.bin.path):/usr/bin"))
        let error = await #expect(throws: LaunchProblem.self) {
            try await resolver.resolve(
                LaunchRequest(provider: .codex, workingDirectory: sandbox.project.path), for: run)
        }
        guard case .executableNotFound(.codex, let searched) = error else {
            Issue.record("unexpected \(String(describing: error))")
            return
        }
        #expect(searched.prefix(2) == [sandbox.bin.path, "/usr/bin"])
        #expect(searched.contains(sandbox.home.appending(path: ".local/bin").path))
        #expect(searched.last == sandbox.root.appending(path: "no-homebrew").path)
    }

    @Test func nonExecutableCLIIsReported() async throws {
        let sandbox = try Sandbox()
        let codex = sandbox.bin.appending(path: "codex").path
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: codex)
        let resolver = sandbox.resolver(path: .success(sandbox.bin.path))
        await #expect(throws: LaunchProblem.notExecutable(path: codex)) {
            try await resolver.resolve(
                LaunchRequest(provider: .codex, workingDirectory: sandbox.project.path), for: run)
        }
    }

    @Test func workingDirectoryProblemsAreReported() async throws {
        let sandbox = try Sandbox()
        let resolver = sandbox.resolver(path: .success("/usr/bin"))
        let missing = sandbox.root.appending(path: "gone").path
        await #expect(throws: LaunchProblem.workingDirectoryMissing(path: missing)) {
            try await resolver.resolve(LaunchRequest(provider: .shell, workingDirectory: missing), for: run)
        }
        let file = sandbox.bin.appending(path: "codex").path
        await #expect(throws: LaunchProblem.workingDirectoryMissing(path: file)) {
            try await resolver.resolve(LaunchRequest(provider: .shell, workingDirectory: file), for: run)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: sandbox.project.path)
        await #expect(throws: LaunchProblem.workingDirectoryNotAccessible(path: sandbox.project.path)) {
            try await resolver.resolve(
                LaunchRequest(provider: .shell, workingDirectory: sandbox.project.path), for: run)
        }
    }

    @Test func otherLoginShellsWrapCLIsWithZsh() {
        #expect(LoginShell(path: "/opt/homebrew/bin/fish").commandWrapper == "/bin/zsh")
        #expect(LoginShell(path: "/bin/bash").commandWrapper == "/bin/bash")
        #expect(
            LoginShell(path: "/bin/bash").wrapperArguments(running: "/x/codex", ["a"], in: "/p", path: "/b") == [
                "-l", "-c", LoginShell.wrapperScript, "bash", "/p", "/b", "/x/codex", "a",
            ])
    }

    /// The wrapper runs the login startup files of the system, where
    /// `/etc/zprofile` reorders PATH with `path_helper`; the CLI still gets the
    /// probed PATH and the session directory. ZDOTDIR points at an empty
    /// directory, so no startup file of the user is read.
    @Test(arguments: ["/bin/zsh", "/bin/bash"])
    func wrapperKeepsTheProbedPathAndTheDirectory(shell: String) async throws {
        let sandbox = try Sandbox()
        let path = "\(sandbox.bin.path):/usr/bin:/bin"
        let wrapper = LoginShell(path: shell)
        let result = try await ProcessRunner.run(
            wrapper.commandWrapper,
            wrapper.wrapperArguments(
                running: "/bin/sh", ["-c", "/bin/pwd -P; printf '%s\\n' \"$PATH\""], in: sandbox.project.path,
                path: path),
            environment: ["HOME": sandbox.home.path, "ZDOTDIR": sandbox.home.path, "PATH": path])
        #expect(result.termination == .exited(code: 0))
        // `pwd -P` names the real directory: /var is a symlink to /private/var.
        let directory = try #require(realpath(sandbox.project.path, nil))
        defer { free(directory) }
        #expect(result.output == "\(String(cString: directory))\n\(path)\n")
    }

    @Test func wrapperDoesNotStartTheCLIOutsideTheDirectory() async throws {
        let sandbox = try Sandbox()
        let gone = sandbox.root.appending(path: "gone").path
        let wrapper = LoginShell(path: "/bin/zsh")
        let result = try await ProcessRunner.run(
            wrapper.commandWrapper,
            wrapper.wrapperArguments(running: "/bin/echo", ["STARTED"], in: gone, path: "/usr/bin:/bin"),
            environment: ["HOME": sandbox.home.path, "ZDOTDIR": sandbox.home.path, "PATH": "/usr/bin:/bin"])
        #expect(result.termination != .exited(code: 0))
        #expect(!result.output.contains("STARTED"))
    }

    @Test func problemsHaveMessages() {
        #expect(LaunchProblem.workingDirectoryMissing(path: "/x").description == "There is no directory at /x.")
        #expect(
            LaunchProblem.executableNotFound(.claude, searchedDirectories: ["/a", "/b"]).description
                == "claude was not found. Searched: /a, /b.")
    }
}

/// PATH from the interactive login shell (phase 02.3), with startup files made
/// for the test through ZDOTDIR; the user's own files are not read.
@Suite(.serialized)
struct LoginShellPathProbeTests {
    private final class StartupFiles {
        let directory: URL
        let log: URL

        init(zshrc: String) throws {
            directory = try FixturePaths.makeTemporaryDirectory(named: "zdotdir")
            log = directory.appending(path: "probes.log")
            try zshrc.replacing("$LOG", with: log.path).write(
                to: directory.appending(path: ".zshrc"), atomically: true, encoding: .utf8)
        }

        deinit { try? FileManager.default.removeItem(at: directory) }

        var environment: [String: String] {
            [
                "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "HOME": NSHomeDirectory(), "ZDOTDIR": directory.path,
                "TERM": "xterm-256color",
            ]
        }

        var probeCount: Int {
            ((try? String(contentsOf: log, encoding: .utf8)) ?? "").split(separator: "\n").count
        }
    }

    @Test func readsPathFromTheInteractiveStartupFilesOnce() async throws {
        let files = try StartupFiles(zshrc: "echo noise before\nexport PATH=/from/zshrc:$PATH\necho probe >> $LOG\n")
        let probe = LoginShellPathProbe(shell: "/bin/zsh", environment: files.environment)
        async let first = probe.loginPath()
        async let second = probe.loginPath()
        let (a, b) = try await (first, second)
        #expect(a == b)
        #expect(a.hasPrefix("/from/zshrc:"))
        #expect(try await probe.loginPath() == a)
        #expect(files.probeCount == 1)
        await probe.forget()
        _ = try await probe.loginPath()
        #expect(files.probeCount == 2)
    }

    /// A refresh while a probe runs is not answered by that older probe.
    @Test func forgetDuringAProbeStartsANewOne() async throws {
        let files = try StartupFiles(zshrc: "sleep 1\nexport PATH=/before:$PATH\necho probe >> $LOG\n")
        let probe = LoginShellPathProbe(shell: "/bin/zsh", environment: files.environment)
        async let early = probe.loginPath()
        try await Task.sleep(for: .milliseconds(300))
        try "export PATH=/after:$PATH\necho probe >> \(files.log.path)\n".write(
            to: files.directory.appending(path: ".zshrc"), atomically: true, encoding: .utf8)
        await probe.forget()
        let refreshed = try await probe.loginPath()
        #expect(refreshed.hasPrefix("/after:"))
        #expect(try await early.hasPrefix("/before:"))
        #expect(try await probe.loginPath() == refreshed)
        #expect(files.probeCount == 2)
    }

    @Test func aHangingStartupFileTimesOut() async throws {
        let files = try StartupFiles(zshrc: "sleep 30\n")
        let probe = LoginShellPathProbe(shell: "/bin/zsh", environment: files.environment, timeout: .seconds(1))
        let error = await #expect(throws: LaunchProblem.self) { try await probe.loginPath() }
        guard case .shellEnvironmentUnavailable(let reason) = error else {
            Issue.record("unexpected \(String(describing: error))")
            return
        }
        #expect(reason.contains("did not finish"))
    }
}
