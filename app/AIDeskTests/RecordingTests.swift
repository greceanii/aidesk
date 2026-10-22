import AIDeskCore
import AppKit
import Foundation
import SwiftTerm
import Testing

@testable import AIDesk

extension RuntimeTests {
    /// The terminal recording of real PTY runs (05.5, 05.6): every output byte
    /// reaches the disk, memory stays bounded, and a replay shows what the live
    /// terminal showed. Nested in `RuntimeTests`, so its bursts never run at
    /// the same time as the runtime's measurement of the main thread.
    @MainActor
    @Suite(.serialized) final class RecordingTests {
        private let harness = RuntimeHarness()
        private let base: URL

        init() throws {
            base = FileManager.default.temporaryDirectory.appending(
                path: "aidesk-recording-\(UUID().uuidString) ✳", directoryHint: .isDirectory)
        }

        deinit {
            try? FileManager.default.removeItem(at: base)
        }

        private func recorder(for run: RunIdentity, policy: TranscriptPolicy = .standard) -> TranscriptRecorder {
            TranscriptRecorder(
                run: run, directory: base.appending(path: run.run.description), policy: policy, time: SystemTimeSource()
            )
        }

        private func start(
            _ launch: (RunIdentity) -> ResolvedLaunch, policy: TranscriptPolicy = .standard,
            size: TerminalSize = TerminalSize(columns: 100, rows: 30)
        ) throws -> (RunIdentity, RunTerminal, TranscriptRecorder) {
            let run = RunIdentity.make()
            let recorder = recorder(for: run, policy: policy)
            try harness.runtime.start(launch(run), as: run, size: size, recorder: recorder)
            return (run, try #require(harness.runtime.terminal(for: run)), recorder)
        }

        /// The recording as the history reads it, off the main actor as in the
        /// app: other suites measure the main thread meanwhile.
        private func load(_ recorder: TranscriptRecorder, tail: Int64? = nil) async -> TranscriptReader.Loaded {
            let directory = recorder.directory
            let run = recorder.run
            let (reconciled, loaded) = await Task.detached {
                // The index rebuilt from the files, which `finish` closed.
                let reconciled = TranscriptArchive.reconcile(run: run, directory: directory, startedAt: .now)
                return (
                    reconciled, TranscriptReader.load(segments: reconciled.segments, in: directory, tailBytes: tail)
                )
            }.value
            #expect(reconciled.problems.isEmpty)
            return loaded
        }

        private func output(_ loaded: TranscriptReader.Loaded) -> String {
            let bytes = loaded.records.reduce(into: Data()) { data, record in
                if case .output(let chunk, _) = record { data.append(chunk) }
            }
            return String(decoding: bytes, as: UTF8.self)
        }

        /// 60 000 lines (4.9 MB, two segments) through a hidden terminal: the
        /// terminal keeps its 5000 lines, the disk has every line in order.
        @Test func aLargeOutputIsOnDiskWhileTheTerminalStaysBounded() async throws {
            let lines = 60_000
            let (run, terminal, recorder) = try start({ FixtureLaunch.zsh("burst.sh", ["\(lines)"], run: $0) })
            // The screen only: reading the whole buffer every poll would slow the burst.
            #expect(
                await eventually(.seconds(120)) {
                    terminal.view.visibleRowsText(0..<30).contains { $0.contains("BURST-DONE \(lines)") }
                })
            harness.runtime.write(Array("\r".utf8), to: run)
            #expect(await eventually(.seconds(10)) { harness.runtime.lifecycle(of: run)?.state.isFinal == true })
            let final = recorder.finish()
            #expect(final.state == .complete)
            #expect(final.lostBytes == 0)
            // 80 bytes and CR LF per line, the done line, the echoed Enter.
            #expect(final.recordedBytes >= Int64(lines * 81))

            let buffer = terminal.text
            let scrollback = await Task.detached { buffer.split(whereSeparator: \.isNewline).count }.value
            #expect(scrollback <= RunTerminal.scrollbackLines + 40)

            let loaded = await load(recorder)
            #expect(loaded.problems.isEmpty)
            // Off the main actor: other suites measure it meanwhile.
            let numbers = await Task.detached { [loaded] in
                let text = String(
                    decoding: loaded.records.reduce(into: Data()) { data, record in
                        if case .output(let chunk, _) = record { data.append(chunk) }
                    }, as: UTF8.self)
                // "\r\n" is one Character in Swift: split on any line break.
                return text.split(whereSeparator: \.isNewline).compactMap { line -> Int? in
                    guard line.hasPrefix("burst line ") else { return nil }
                    return Int(line.dropFirst(11).prefix(8))
                }
            }.value
            #expect(numbers.count == lines)
            let inOrder = numbers == Array(1...lines)
            #expect(inOrder)
            let stored = TranscriptArchive.storedBytes(in: recorder.directory)
            print("RECORDING: \(final.recordedBytes) output bytes, \(stored) on disk, \(loaded.records.count) records")
        }

        /// The replay of a recording shows the same screen and scrollback as
        /// the live terminal, with a resize in the middle. (SwiftTerm does not
        /// expose cell colours; the same bytes go through the same engine.)
        @Test func aReplayShowsWhatTheLiveTerminalShowed() async throws {
            let (run, terminal, recorder) = try start({ FixtureLaunch.zsh("ansi-colors.sh", run: $0) })
            #expect(await eventually { terminal.text.contains("ANSI-READY") })
            terminal.resize(to: TerminalSize(columns: 72, rows: 20))
            #expect(await eventually { terminal.size == TerminalSize(columns: 72, rows: 20) })
            harness.runtime.write(Array("done\r".utf8), to: run)
            #expect(await eventually(.seconds(10)) { harness.runtime.lifecycle(of: run)?.state.isFinal == true })
            recorder.finish()

            let history = HistoryTerminal(run: run, palette: TerminalPalette(isDark: false))
            await history.replay(await load(recorder))
            #expect(history.view.terminalDimensions.cols == 72)
            #expect(history.text == terminal.text)
            #expect(!history.text.isEmpty)
            // The screen rows match too: text, wrapping and cell widths.
            let live = terminal.view.terminalStateSnapshot()
            let replayed = history.view.terminalStateSnapshot()
            #expect(live.visibleRows == replayed.visibleRows)
            #expect(live.cursor.col == replayed.cursor.col && live.cursor.row == replayed.cursor.row)
        }

        @Test func aBurstPastTheScrollbackReplaysTheSameTail() async throws {
            let (run, terminal, recorder) = try start({ FixtureLaunch.zsh("burst.sh", ["12000"], run: $0) })
            #expect(
                await eventually(.seconds(60)) {
                    terminal.view.visibleRowsText(0..<30).contains { $0.contains("BURST-DONE 12000") }
                })
            harness.runtime.write(Array("\r".utf8), to: run)
            #expect(await eventually(.seconds(10)) { harness.runtime.lifecycle(of: run)?.state.isFinal == true })
            recorder.finish()
            let history = HistoryTerminal(run: run, palette: TerminalPalette(isDark: false))
            await history.replay(await load(recorder))
            #expect(history.text == terminal.text)
        }

        /// A replay while the history is in a window gives what one outside a
        /// window gives: every recorded size applies, nothing resizes it midway.
        @Test func aReplayInAWindowHonoursTheRecordedSizes() async throws {
            let directory = base.appending(path: "window")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let run = RunIdentity.make()
            let segment = TranscriptSegment(run: run, index: 1, firstOffset: 0, startedAt: .now)
            var bytes = TranscriptFormat.header(firstOffset: 0)
            for record: TranscriptFormat.Record in [
                .size(TerminalSize(columns: 80, rows: 24), at: .now),
                .output(Data("\u{1b}[2J\u{1b}[Hbefore".utf8), at: .now),
                .size(TerminalSize(columns: 72, rows: 20), at: .now),
                .output(Data("\u{1b}[20;70HXYZABC\r\nNEXT".utf8), at: .now),
            ] {
                TranscriptFormat.append(record, to: &bytes)
            }
            try Data(bytes).write(to: directory.appending(path: segment.fileName))
            let loaded = TranscriptReader.load(segments: [segment], in: directory, tailBytes: nil)

            let outside = HistoryTerminal(run: run, palette: TerminalPalette(isDark: false))
            await outside.replay(loaded)
            let shown = HistoryTerminal(run: run, palette: TerminalPalette(isDark: false))
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.borderless],
                backing: .buffered, defer: false)
            window.contentView = shown.view
            defer { window.contentView = nil }
            await shown.replay(loaded)
            #expect(shown.view.terminalDimensions.cols == 72)
            #expect(shown.view.terminalDimensions.rows == 20)
            #expect(
                shown.view.terminalStateSnapshot().visibleRows == outside.view.terminalStateSnapshot().visibleRows)
        }

        /// A font size chosen while a page replays (PR 14 review): the page
        /// is replayed at the size it started with, so its recorded grid
        /// sizes hold, then shown at the new size, as if the size changed
        /// after the replay.
        @Test func aFontChangeDuringAReplayIsKept() async throws {
            var loaded = TranscriptReader.load(segments: [], in: base, tailBytes: nil)
            loaded.records =
                (0..<200).map { .output(Data("line \($0)\r\n".utf8), at: .now) }
                + [.size(TerminalSize(columns: 72, rows: 20), at: .now), .output(Data("END".utf8), at: .now)]
            let run = RunIdentity.make()
            let changed = HistoryTerminal(run: run, palette: TerminalPalette(isDark: false), fontSize: 12)
            let replay = Task { await changed.replay(loaded, batchBytes: 1) }
            for _ in 0..<20 { await Task.yield() }
            #expect(changed.page == nil, "the size changes before the replay is done")
            changed.fontSize = 16
            await replay.value
            let after = HistoryTerminal(run: run, palette: TerminalPalette(isDark: false), fontSize: 12)
            await after.replay(loaded)
            after.fontSize = 16
            #expect(changed.view.font.pointSize == 16)
            #expect(changed.view.terminalDimensions.cols == after.view.terminalDimensions.cols)
            #expect(changed.view.terminalDimensions.rows == after.view.terminalDimensions.rows)
            #expect(changed.text == after.text)
        }

        /// A recording the app may not write: the run is not affected.
        @Test func aDeniedRecordingLeavesTheRunWorking() async throws {
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: base.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: base.path) }
            let (run, terminal, recorder) = try start({ FixtureLaunch.zsh("silent.sh", run: $0) })
            #expect(await eventually { terminal.text.contains("SILENT-READY") })
            #expect(recorder.recording.state == .failed)
            #expect(recorder.recording.lostBytes > 0)
            harness.runtime.write(Array("still typing\r".utf8), to: run)
            #expect(await eventually(.seconds(10)) { harness.runtime.lifecycle(of: run)?.state == .exited })
            #expect(harness.runtime.lifecycle(of: run)?.exitCode == 0)
        }

        /// The input written to the PTY is not recorded: typed without echo
        /// (raw mode, like a password prompt), the text never reaches the recording.
        @Test func theRecordingHoldsOutputOnlyNeverInput() async throws {
            let (run, terminal, recorder) = try start({ FixtureLaunch.python("keybytes.py", run: $0) })
            #expect(await eventually { terminal.text.contains("READY") })
            // Echo off: the program prints the bytes as hex, never the text.
            harness.runtime.write(Array("s3cret-typed\r".utf8), to: run)
            harness.runtime.write(Array("QUIT\r".utf8), to: run)
            #expect(await eventually(.seconds(10)) { harness.runtime.lifecycle(of: run)?.state.isFinal == true })
            recorder.finish()
            let text = output(await load(recorder))
            #expect(text.contains("73 33 63"))  // "s3c" as the program printed it
            #expect(!text.contains("s3cret-typed"))
        }
    }
}
