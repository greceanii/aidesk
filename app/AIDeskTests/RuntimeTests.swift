import AIDeskCore
import AppKit
import Foundation
import SwiftTerm
import Testing

@testable import AIDesk

/// The PTY runtime with deterministic fixtures (phase 02 checks): input,
/// Unicode, alternate screen, resize, burst, silent idle, exit codes, the
/// process tree and descriptors, attach / detach. One suite, serialized, so
/// descriptor and process checks see only their own runs.
@MainActor
@Suite(.serialized)
struct RuntimeTests {
    // MARK: Input, output and exit

    @Test func inputReachesTheProgramAndTheExitCodeIsKept() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.zsh("silent.sh", run: $0) }
        #expect(await eventually { terminal.text.contains("SILENT-READY") })
        #expect(harness.runtime.liveRuns == [run])
        #expect(harness.runtime.lifecycle(of: run)?.state == .running)

        harness.runtime.write(Array("hello there\r".utf8), to: run)
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state == .exited })
        #expect(terminal.text.contains("GOT hello there"))
        #expect(harness.runtime.lifecycle(of: run)?.exitCode == 0)
        #expect(harness.runtime.liveRuns.isEmpty)
        // The events reach the harness through a stream, a moment after the state.
        #expect(await eventually { harness.changes(of: run).count == 3 })
        let changes = harness.changes(of: run)
        #expect(changes.first == .launchRequested)
        #expect(changes.last == .exited(code: 0))
        await harness.finish()
    }

    @Test func nonzeroExitIsAnExitNotAFailure() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.zsh("exit-with.sh", ["3"], run: $0) }
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state.isFinal == true })
        let lifecycle = try #require(harness.runtime.lifecycle(of: run))
        #expect(lifecycle.state == .exited)
        #expect(lifecycle.exitCode == 3)
        // The output arrived before the run was reported as ended.
        #expect(terminal.text.contains("EXIT 3"))
        await harness.finish()
    }

    /// 09 (found by a failing timeline test): a program that exits before
    /// the runtime reads its process facts still started. The kernel gives
    /// nothing about a process once it exited (a zombie), so the start is
    /// recorded with what is known; before, such a run went from requested
    /// to exited without a start, a PID or a length.
    @Test func aProgramThatExitsAtOnceStillStarted() async throws {
        // The facts are read 0.1 s late, as on a busy Mac: `true` is gone by then.
        let harness = RuntimeHarness(
            runtime: PTYSessionRuntime(identity: { pid in
                usleep(100_000)
                return ProcessInspector.identity(of: pid)
            }))
        var runs: [RunIdentity] = []
        for _ in 0..<5 {
            let (run, _) = try harness.start { FixtureLaunch.program("/usr/bin/true", [], run: $0) }
            runs.append(run)
        }
        #expect(await eventually { runs.allSatisfy { harness.runtime.lifecycle(of: $0)?.state.isFinal == true } })
        let unstarted = runs.filter { harness.runtime.lifecycle(of: $0)?.leader == nil }
        #expect(unstarted.isEmpty, "\(unstarted.count) of \(runs.count) runs have no start")
        #expect(runs.allSatisfy { harness.runtime.lifecycle(of: $0)?.state == .exited })
        await harness.finish()
    }

    /// 09 (review of phase 09): a live program whose facts the kernel
    /// refuses (one of another user, such as a set-user-ID program) gets no
    /// made-up identity, which would make it look gone to Stop: it stays
    /// without a leader, and Stop ends it through the engine.
    @Test func aLiveProgramWithoutFactsCanStillBeStopped() async throws {
        let harness = RuntimeHarness(runtime: PTYSessionRuntime(identity: { _ in nil }))
        let (run, terminal) = try harness.start { FixtureLaunch.zsh("silent.sh", run: $0) }
        #expect(await eventually { terminal.text.contains("SILENT-READY") })
        #expect(harness.runtime.lifecycle(of: run)?.leader == nil)
        #expect(harness.runtime.liveRuns == [run])
        let outcome = await harness.runtime.stop(
            run, mode: .forced(EscalationPolicy(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        #expect(outcome.lifecycle.state.isFinal)
        #expect(harness.runtime.liveRuns.isEmpty)
        await harness.finish()
    }

    /// 09 (RISKS Q33): the app raises its open-file limit at launch, and a
    /// run's program inherits it, as in an IDE's terminal.
    @Test func aRunInheritsTheAppsOpenFileLimit() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start {
            FixtureLaunch.program("/bin/zsh", ["-f", "-c", "echo LIMIT $(ulimit -n)"], run: $0)
        }
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state.isFinal == true })
        var limit = rlimit()
        getrlimit(RLIMIT_NOFILE, &limit)
        #expect(UInt64(limit.rlim_cur) >= FileLimit.standard)
        #expect(terminal.text.contains("LIMIT \(limit.rlim_cur)"))
        await harness.finish()
    }

    @Test func unicodeArrivesIntact() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start {
            FixtureLaunch.program("/bin/cat", [FixturePaths.fixture("unicode.txt")], run: $0)
        }
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state == .exited })
        let expected = try String(contentsOfFile: FixturePaths.fixture("unicode.txt"), encoding: .utf8)
        for line in expected.split(separator: "\n") {
            // Combining sequences may be stored precomposed, so compare canonically.
            #expect(
                terminal.text.precomposedStringWithCanonicalMapping.contains(line.precomposedStringWithCanonicalMapping)
            )
        }
        await harness.finish()
    }

    /// Working directory with a space and Cyrillic, and the run's environment.
    @Test func runsInTheGivenDirectoryWithItsOwnEnvironment() async throws {
        let directory = try FixturePaths.makeTemporaryDirectory(
            named: "proj \u{043F}\u{0440}\u{043E}\u{0435}\u{043A}\u{0442}")
        defer { try? FileManager.default.removeItem(at: directory) }
        let harness = RuntimeHarness()
        // The environment of this test process: it was started from a
        // terminal and an agent, so it has their markers.
        let appEnvironment = ProcessInfo.processInfo.environment.merging(["CLAUDECODE": "1", "ITERM_SESSION_ID": "w0"])
        {
            _, marker in marker
        }
        // Wide enough that no line wraps.
        let (run, terminal) = try harness.start(
            { run in
                ResolvedLaunch(
                    executable: "/bin/zsh", arguments: ["-f", "-c", "pwd -P; /usr/bin/env | /usr/bin/sort"],
                    workingDirectory: directory.path,
                    environment: FixtureLaunch.environment(for: run, appEnvironment: appEnvironment))
            }, size: .init(columns: 400, rows: 60))
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state == .exited })
        let lines = terminal.lines
        let real = try #require(realpath(directory.path, nil))
        defer { free(real) }
        #expect(lines.contains(String(cString: real)))
        #expect(lines.contains("AIDESK_SESSION_ID=\(run.session)"))
        #expect(lines.contains("AIDESK_RUN_ID=\(run.run)"))
        #expect(lines.contains("TERM=xterm-256color"))
        #expect(lines.contains("TERM_PROGRAM=AIDesk"))
        #expect(!lines.contains { $0.hasPrefix("CLAUDECODE=") || $0.hasPrefix("ITERM_SESSION_ID=") })
        #expect(!lines.contains { $0.hasPrefix("DYLD_") || $0.hasPrefix("XCTest") })
        await harness.finish()
    }

    /// Selection and Copy through the view's own actions (the Edit menu
    /// path); the mouse gesture is a manual check.
    @Test func selectionCopiesTheTerminalText() async throws {
        let pasteboard = NSPasteboard.general
        let saved = pasteboard.string(forType: .string)
        defer {
            pasteboard.clearContents()
            if let saved { pasteboard.setString(saved, forType: .string) }
        }
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.program("/bin/echo", ["selection-check"], run: $0) }
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state == .exited })
        pasteboard.clearContents()
        terminal.view.selectAll(nil)
        terminal.view.copy(self)
        #expect(pasteboard.string(forType: .string)?.contains("selection-check") == true)
        await harness.finish()
    }

    // MARK: Screen state

    @Test func alternateScreenSurvivesHidingAndRestoresTheNormalScreen() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.python("altscreen.py", run: $0) }
        #expect(await eventually { terminal.bufferText(.alt).contains("ALT-SCREEN") })
        let first = TestWindow()
        let second = TestWindow()
        defer {
            first.close()
            second.close()
        }
        first.show(terminal)
        first.container.detach()
        second.show(terminal)
        #expect(
            terminal.text.contains("ALT-SCREEN"), "the active buffer is not the alternate screen after re-attaching")
        harness.runtime.write(Array("x".utf8), to: run)
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state == .exited })
        #expect(terminal.bufferText(.normal).contains("ALT-EXIT"))
        #expect(!terminal.bufferText(.normal).contains("ALT-SCREEN"))
        await harness.finish()
    }

    @Test func resizeReachesTheProgram() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start(
            { FixtureLaunch.zsh("winch.sh", run: $0) }, size: .init(columns: 100, rows: 30))
        #expect(await eventually { terminal.text.contains("SIZE 30 100") })
        harness.runtime.resize(run, to: TerminalSize(columns: 80, rows: 24))
        #expect(await eventually { terminal.text.contains("SIZE 24 80") })
        #expect(terminal.size == TerminalSize(columns: 80, rows: 24))
        // Attached, the terminal follows its container: the window's grid.
        let window = TestWindow(size: NSSize(width: 700, height: 420))
        defer { window.close() }
        window.show(terminal)
        let shown = terminal.size
        #expect(shown != TerminalSize(columns: 80, rows: 24))
        #expect(await eventually { terminal.text.contains("SIZE \(shown.rows) \(shown.columns)") })
        await harness.finish()
    }

    /// 02.5: a terminal no window ever showed keeps reading, so a program
    /// writing 16 MB does not block, and the main thread stays responsive (02.7).
    ///
    /// The main thread's number belongs to the app alone: the Release app's
    /// longest stall during a hidden burst is measured by
    /// `Scripts/perf-scale.sh d` and perf-smoke's large output (phase 09).
    /// Here the test host's main thread is shared with every suite running
    /// beside this one, which took it for 0.7–1.3 s on a busy Mac (RISKS
    /// Q37), so the test fails only on a freeze a user would call a hang.
    @Test func hiddenBurstDoesNotBlockTheProgramOrTheMainThread() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.zsh("burst.sh", ["200000"], run: $0) }
        var longestGap = Duration.zero
        var last = ContinuousClock.now
        let done = await eventually(.seconds(60)) {
            let now = ContinuousClock.now
            longestGap = max(longestGap, now - last)
            last = now
            return terminal.lines.contains("BURST-DONE 200000")
        }
        #expect(done, "the hidden burst did not finish")
        #expect(terminal.view.window == nil)
        #expect(longestGap < .seconds(3), "the main thread was blocked for \(longestGap)")
        // The last lines are on screen after showing it.
        let window = TestWindow()
        defer { window.close() }
        window.show(terminal)
        #expect(terminal.text.contains("burst line 00200000"))
        harness.runtime.write([13], to: run)
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state == .exited })
        await harness.finish()
    }

    @Test func silentRunStaysRunning() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.zsh("silent.sh", run: $0) }
        #expect(await eventually { terminal.text.contains("SILENT-READY") })
        try await Task.sleep(for: .seconds(1))
        #expect(harness.runtime.lifecycle(of: run)?.state == .running)
        #expect(harness.changes(of: run).count == 2)
        await harness.finish()
    }

    /// 02.8, 02.11: 50 attach / detach cycles keep the run, the PID, the
    /// output and an unfinished input line.
    @Test func fiftyAttachDetachCyclesKeepTheRunAndItsState() async throws {
        let harness = RuntimeHarness()
        let (ticker, tickerTerminal) = try harness.start { FixtureLaunch.zsh("ticker.sh", ["0.02"], run: $0) }
        let (shell, shellTerminal) = try harness.start { FixtureLaunch.interactiveShell(run: $0) }
        #expect(await eventually { tickerTerminal.text.contains("tick 3 ") })
        let leader = try #require(harness.runtime.lifecycle(of: ticker)?.leader)
        let first = TestWindow()
        let second = TestWindow(size: NSSize(width: 640, height: 400))
        defer {
            first.close()
            second.close()
        }
        // An unfinished line in the shell: typed, not sent.
        second.show(shellTerminal)
        #expect(await eventually { shellTerminal.text.contains("%") || shellTerminal.text.contains("#") })
        harness.runtime.write(Array("echo kept-input".utf8), to: shell)
        #expect(await eventually { shellTerminal.text.contains("echo kept-input") })

        for cycle in 0..<50 {
            let window = cycle.isMultiple(of: 2) ? first : second
            window.show(tickerTerminal)
            window.container.detach()
            (cycle.isMultiple(of: 3) ? first : second).show(shellTerminal)
            if cycle.isMultiple(of: 5) { second.container.detach() }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(harness.runtime.lifecycle(of: ticker)?.leader == leader)
        #expect(harness.runtime.liveRuns.count == 2)
        #expect(harness.changes(of: ticker).count == 2, "a re-attach changed the run")
        // Ticks kept coming without a gap while the view moved.
        let ticks = tickerTerminal.lines.compactMap { line -> Int? in
            let parts = line.split(separator: " ")
            return parts.count >= 2 && parts[0] == "tick" ? Int(parts[1]) : nil
        }
        #expect(ticks.count > 20)
        #expect(zip(ticks, ticks.dropFirst()).allSatisfy { $1 == $0 + 1 })
        // The unfinished line is still there and runs on Enter.
        #expect(shellTerminal.text.contains("echo kept-input"))
        harness.runtime.write([13], to: shell)
        #expect(await eventually { shellTerminal.lines.contains("kept-input") })
        await harness.finish()
    }

    // MARK: Stop, process tree, descriptors

    /// 02.9: a forced stop ends the run's whole tree, including a process in
    /// its own group, and nothing else; no zombie is left.
    @Test func forcedStopEndsTheOwnTreeAndNothingElse() async throws {
        // A process of the same user outside the run, which the stop must not reach.
        let bystander = Process()
        bystander.executableURL = URL(filePath: "/bin/sleep")
        bystander.arguments = ["100"]
        try bystander.run()
        defer { bystander.terminate() }
        let bystanderIdentity = try #require(ProcessInspector.identity(of: bystander.processIdentifier))
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.zsh("own-group-tree.sh", run: $0) }
        #expect(await eventually { terminal.lines.contains("TREE-READY") })
        let tree = try ["CHILD", "GRANDCHILD", "OWN-GROUP"].map { label in
            try #require(Self.printedPID(label, in: terminal), "no \(label) line")
        }
        let leader = try #require(harness.runtime.lifecycle(of: run)?.leader)

        let outcome = await harness.runtime.stop(
            run, mode: .forced(EscalationPolicy(terminateGrace: .seconds(2), killGrace: .seconds(1))))
        #expect(outcome.survivors.isEmpty)
        #expect(outcome.lifecycle.state == .interrupted)
        #expect(outcome.lifecycle.stopWasRequested)
        #expect(!ProcessInspector.isAlive(leader))
        for pid in tree {
            #expect(await eventually(.seconds(3)) { kill(pid, 0) == -1 && errno == ESRCH }, "process \(pid) survived")
        }
        #expect(ProcessInspector.isAlive(bystanderIdentity), "the stop reached a process outside the run")
        #expect(await eventually(.seconds(3)) { !ProcessInspector.zombieChildren(of: getpid()).contains(leader.pid) })
        await harness.finish()
    }

    @Test func forcedStopEscalatesToKill() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.zsh("own-group-tree.sh", ["--ignore-term"], run: $0) }
        #expect(await eventually { terminal.lines.contains("TREE-READY") })
        let outcome = await harness.runtime.stop(
            run, mode: .forced(EscalationPolicy(terminateGrace: .milliseconds(500), killGrace: .seconds(1))))
        #expect(outcome.survivors.isEmpty)
        #expect(outcome.lifecycle.terminationSignal == SIGKILL)
        #expect(terminal.text.contains("HUP-IGNORED"))
        await harness.finish()
    }

    /// The graceful stop is the program's own exit: Ctrl+C twice.
    @Test func gracefulStopPressesCtrlC() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start {
            FixtureLaunch.zsh("interrupt-twice.sh", run: $0, graceful: .interruptKeys(times: 3))
        }
        #expect(await eventually { terminal.text.contains("INTERRUPT-READY") })
        let outcome = await harness.runtime.stop(run, mode: .graceful(timeout: .seconds(3), then: .standard))
        #expect(outcome.lifecycle.state == .exited)
        #expect(outcome.lifecycle.exitCode == 0)
        #expect(terminal.text.contains("INTERRUPT 2"))
        await harness.finish()
    }

    /// A shell stops gracefully on hang-up, as when a terminal window closes,
    /// and its jobs go with it.
    @Test func gracefulStopHangsUpAShell() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.interactiveShell(run: $0) }
        harness.runtime.write(Array("sleep 1000 & echo JOB $!\r".utf8), to: run)
        #expect(await eventually { terminal.lines.contains { $0.hasPrefix("JOB ") } })
        let job = try #require(Self.printedPID("JOB", in: terminal))
        let outcome = await harness.runtime.stop(run, mode: .graceful(timeout: .seconds(3), then: .standard))
        // zsh passes SIGHUP to its jobs and exits by itself (zsh 5.9: code 1).
        #expect(outcome.lifecycle.state == .exited, "ended as \(String(describing: outcome.lifecycle))")
        #expect(outcome.survivors.isEmpty)
        #expect(await eventually(.seconds(3)) { kill(job, 0) == -1 && errno == ESRCH })
        await harness.finish()
    }

    /// Ctrl-C typed by the user is input: it interrupts the foreground job,
    /// the session keeps running (`CLI-INTEGRATION.md`).
    @Test func ctrlCIsInputNotAStop() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.interactiveShell(run: $0) }
        harness.runtime.write(Array("sleep 100\r".utf8), to: run)
        try await Task.sleep(for: .milliseconds(300))
        terminal.sendInterrupt()
        // SIGINT ends the foreground job only; the shell reads the next line.
        harness.runtime.write(Array("echo AFTER-SLEEP $?\r".utf8), to: run)
        #expect(await eventually { terminal.lines.contains("AFTER-SLEEP 130") })
        #expect(harness.runtime.lifecycle(of: run)?.state == .running)
        harness.runtime.write(Array("exit 3\r".utf8), to: run)
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state == .exited })
        #expect(harness.runtime.lifecycle(of: run)?.exitCode == 3)
        await harness.finish()
    }

    /// A process killed from outside is interrupted, not a requested stop.
    @Test func externalSignalIsReportedWithItsName() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.zsh("silent.sh", run: $0) }
        #expect(await eventually { terminal.text.contains("SILENT-READY") })
        let leader = try #require(harness.runtime.lifecycle(of: run)?.leader)
        kill(leader.pid, SIGKILL)
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state.isFinal == true })
        let lifecycle = try #require(harness.runtime.lifecycle(of: run))
        #expect(lifecycle.state == .interrupted)
        #expect(lifecycle.terminationSignal == SIGKILL)
        #expect(!lifecycle.stopWasRequested)
        await harness.finish()
    }

    /// ADR-002: a run inherits no descriptor of the app, including the PTYs
    /// of the runs started before it.
    @Test func runsInheritOnlyTheirOwnTerminal() async throws {
        let harness = RuntimeHarness()
        let (_, first) = try harness.start { FixtureLaunch.zsh("silent.sh", run: $0) }
        #expect(await eventually { first.text.contains("SILENT-READY") })
        let (second, _) = try harness.start { FixtureLaunch.program("/bin/sleep", ["100"], run: $0) }
        let pid = try #require(harness.runtime.lifecycle(of: second)?.leader?.pid)
        #expect(await eventually { ProcessInspector.openDescriptors(of: pid) == [0, 1, 2] })
        #expect(ProcessInspector.openDescriptors(of: pid) == [0, 1, 2])
        if ProcessInspector.openDescriptors(of: pid) != [0, 1, 2] {
            // Names the leaked files; phase 02 found the window's saved state and the Metal cache.
            let lsof = try await ProcessRunner.run(
                "/usr/sbin/lsof", ["-p", "\(pid)"], environment: ["PATH": "/usr/bin:/bin"])
            Issue.record("descriptors of the second run:\n\(lsof.output)")
        }
        await harness.finish()
    }

    @Test func aRunStartsOnce() async throws {
        let harness = RuntimeHarness()
        let (run, _) = try harness.start { FixtureLaunch.zsh("silent.sh", run: $0) }
        #expect(throws: LaunchProblem.spawnFailed(errno: EBUSY)) {
            try harness.runtime.start(
                FixtureLaunch.zsh("silent.sh", run: run), as: run, size: .init(columns: 80, rows: 24))
        }
        #expect(harness.runtime.liveRuns == [run])
        await harness.finish()
    }

    /// A program that cannot be executed ends at once with 127 (the shell
    /// convention) and leaves no live run.
    @Test func unexecutableProgramLeavesNoLiveRun() async throws {
        let harness = RuntimeHarness()
        let (run, _) = try harness.start { FixtureLaunch.program("/nonexistent/aidesk-program", run: $0) }
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state.isFinal == true })
        #expect(harness.runtime.lifecycle(of: run)?.exitCode == 127)
        #expect(harness.runtime.liveRuns.isEmpty)
        #expect(harness.runtime.discard(run))
        #expect(harness.runtime.terminal(for: run) == nil)
        await harness.finish()
    }

    @Test func liveRunIsNeverDiscarded() async throws {
        let harness = RuntimeHarness()
        let (run, _) = try harness.start { FixtureLaunch.zsh("silent.sh", run: $0) }
        #expect(!harness.runtime.discard(run))
        #expect(harness.runtime.terminal(for: run) != nil)
        await harness.finish()
    }

    /// A leader that ends by itself (here killed from outside, like a crash)
    /// can leave a process in its own group running, as Codex does with MCP
    /// servers. The run keeps it: Quit counts it, Close refuses, Stop ends it.
    @Test func leftoversOfALeaderThatEndedStayTheRunsUntilStopped() async throws {
        let harness = RuntimeHarness()
        let (run, terminal) = try harness.start { FixtureLaunch.zsh("own-group-tree.sh", run: $0) }
        #expect(await eventually { terminal.lines.contains("TREE-READY") })
        let ownGroupPID = try #require(Self.printedPID("OWN-GROUP", in: terminal))
        let ownGroup = try #require(ProcessInspector.identity(of: ownGroupPID))
        defer { if ProcessInspector.isAlive(ownGroup) { kill(ownGroupPID, SIGKILL) } }
        let leader = try #require(harness.runtime.lifecycle(of: run)?.leader)

        kill(leader.pid, SIGKILL)
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state.isFinal == true })
        #expect(harness.runtime.lifecycle(of: run)?.stopWasRequested == false)
        #expect(harness.runtime.leftovers(of: run).contains(ownGroup))
        #expect(harness.runtime.liveRuns == [run])
        #expect(!harness.runtime.discard(run))

        let outcome = await harness.runtime.stop(
            run, mode: .forced(EscalationPolicy(terminateGrace: .seconds(2), killGrace: .seconds(1))))
        #expect(outcome.survivors.isEmpty)
        #expect(outcome.lifecycle.terminationSignal == SIGKILL)
        #expect(!ProcessInspector.isAlive(ownGroup))
        #expect(harness.runtime.liveRuns.isEmpty)
        #expect(harness.runtime.discard(run))
        await harness.finish()
    }

    /// 09 (review of phase 09): the leader can end while a stop still ends
    /// its tree; the run's end event must not let the run be discarded
    /// before the stop recorded what survived, or Stop and Quit lose them.
    @Test func aRunIsNotDiscardedWhileItsStopRecordsTheSurvivors() async throws {
        let tree = GatedProcessTree()
        let harness = RuntimeHarness(runtime: PTYSessionRuntime(processTree: tree))
        let (run, terminal) = try harness.start { FixtureLaunch.zsh("silent.sh", run: $0) }
        #expect(await eventually { terminal.text.contains("SILENT-READY") })
        let stop = Task {
            await harness.runtime.stop(
                run, mode: .forced(EscalationPolicy(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        }
        // The leader ended; the tree's stop waits at the gate.
        #expect(await eventually { harness.runtime.lifecycle(of: run)?.state.isFinal == true })
        #expect(!harness.runtime.canDiscard(run))
        #expect(!harness.runtime.discard(run))
        tree.open()
        let outcome = await stop.value
        #expect(outcome.survivors == [GatedProcessTree.survivor])
        #expect(harness.runtime.leftovers(of: run) == [GatedProcessTree.survivor])
        #expect(harness.runtime.liveRuns == [run])
        #expect(!harness.runtime.discard(run))
        await harness.finish()
    }

    /// The directory is checked again at the start: the engine ignores a
    /// failed chdir and would run the program in the app's directory.
    @Test func aMissingDirectoryIsNotReplacedByAnother() async throws {
        let harness = RuntimeHarness()
        let missing = NSTemporaryDirectory() + "aidesk-missing-\(UUID().uuidString)"
        let run = RunIdentity.make()
        #expect(throws: LaunchProblem.workingDirectoryMissing(path: missing)) {
            try harness.runtime.start(
                FixtureLaunch.zsh("silent.sh", in: missing, run: run), as: run, size: .init(columns: 80, rows: 24))
        }
        #expect(harness.runtime.terminal(for: run) == nil)
        #expect(harness.runtime.liveRuns.isEmpty)
        await harness.finish()
    }

    /// The graceful timeout counts from the start of the stop, so Ctrl+C
    /// presses the program ignores do not stretch it.
    @Test func gracefulTimeoutIncludesTheKeyPresses() async throws {
        let harness = RuntimeHarness()
        let script =
            "trap 'echo INT-IGNORED' INT; echo IGNORES-INT; zmodload zsh/zselect; while true; do zselect -t 100; done"
        let (run, terminal) = try harness.start {
            ResolvedLaunch(
                executable: "/bin/zsh", arguments: ["-f", "-c", script], workingDirectory: NSTemporaryDirectory(),
                environment: FixtureLaunch.environment(for: $0), gracefulStop: .interruptKeys(times: 3))
        }
        #expect(await eventually { terminal.lines.contains("IGNORES-INT") })
        let clock = ContinuousClock()
        let start = clock.now
        let outcome = await harness.runtime.stop(
            run,
            mode: .graceful(
                timeout: .seconds(1), then: EscalationPolicy(terminateGrace: .seconds(1), killGrace: .seconds(1))))
        // Three presses 700 ms apart and then the timeout would take 3.1 s.
        #expect(clock.now - start < .milliseconds(2500))
        #expect(outcome.lifecycle.state == .interrupted)
        #expect(terminal.text.contains("INT-IGNORED"))
        await harness.finish()
    }

    // MARK: Terminal signals

    @Test func terminalSignalsReachTheAdapterAndClipboardAccessIsDenied() async throws {
        let pasteboard = NSPasteboard.general
        let saved = pasteboard.string(forType: .string)
        let marker = "aidesk-clipboard-\(UUID().uuidString)"
        pasteboard.clearContents()
        pasteboard.setString(marker, forType: .string)
        defer {
            pasteboard.clearContents()
            if let saved { pasteboard.setString(saved, forType: .string) }
        }
        let harness = RuntimeHarness()
        let run = RunIdentity.make()
        try harness.runtime.start(
            FixtureLaunch.zsh("osc-emitter.sh", run: run), as: run, size: .init(columns: 100, rows: 30))
        let terminal = try #require(harness.runtime.terminal(for: run))
        let received = SignalLog(terminal.signals())
        #expect(await eventually { terminal.text.contains("FILE-CATTED") })
        // OSC events reach the main actor asynchronously, after the output.
        #expect(await eventually { received.signals.contains(.title("title from cat")) })
        try await Task.sleep(for: .milliseconds(200))
        let signals = received.signals
        #expect(signals.contains(.title("fixture title zero")))
        #expect(signals.contains(.title("fixture title two")))
        #expect(signals.contains { if case .workingDirectory = $0 { true } else { false } })
        for code in [9, 99, 777] {
            #expect(signals.contains(.notification(code: code)), "no OSC \(code)")
        }
        #expect(signals.contains(.promptMark("A")))
        #expect(signals.contains(.bell))
        #expect(signals.count(where: { $0 == .clipboardAccessDenied }) == 2)
        // Codes inside a file that was only `cat`-ed arrive too: terminal
        // signals are never provider events (ADR-005).
        #expect(signals.contains(.title("title from cat")))
        #expect(pasteboard.string(forType: .string) == marker, "OSC 52 changed the clipboard")
        await harness.finish()
    }

    static func printedPID(_ label: String, in terminal: RunTerminal) -> Int32? {
        for line in terminal.lines {
            let parts = line.split(separator: " ")
            if parts.count == 2, parts[0] == label { return Int32(parts[1]) }
        }
        return nil
    }
}

/// Collects a terminal's signals on the main actor.
@MainActor
final class SignalLog {
    private(set) var signals: [TerminalSignal] = []
    private var task: Task<Void, Never>?

    init(_ stream: AsyncStream<TimedTerminalSignal>) {
        task = Task { [weak self] in
            for await timed in stream { self?.signals.append(timed.signal) }
        }
    }

    deinit {
        task?.cancel()
    }
}
