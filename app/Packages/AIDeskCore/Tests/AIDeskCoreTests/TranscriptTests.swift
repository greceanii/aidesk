import AIDeskCore
import AIDeskTestSupport
import Foundation
import Synchronization
import Testing

/// The terminal recording of phase 05: the segment format, the recorder,
/// reading in parts and reconciliation after a crash (05.5, 05.6, 05.10).
@Suite final class TranscriptTests {
    private let base: URL
    private let directory: URL
    private let ids = SequentialIDSource()
    private let time = ManualTimeSource()
    private let log = EventLog()

    init() throws {
        base = try FixturePaths.makeTemporaryDirectory(named: "transcripts ✳")
        directory = base.appending(path: "transcripts", directoryHint: .isDirectory)
            .appending(path: "сессия", directoryHint: .isDirectory).appending(path: "run", directoryHint: .isDirectory)
    }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: base.path)
        try? FileManager.default.removeItem(at: base)
    }

    private var run: RunIdentity { RunIdentity(session: SessionID(UUID(0x51)), run: RunID(UUID(0x52))) }

    private func recorder(_ policy: TranscriptPolicy = .standard) -> TranscriptRecorder {
        TranscriptRecorder(run: run, directory: directory, policy: policy, time: time) { [log] event in
            log.events.withLock { $0.append(event) }
        }
    }

    private var recorded: [TranscriptRecorder.Event] { log.events.withLock { $0 } }

    private func closedSegments() -> [TranscriptSegment] {
        recorded.compactMap { if case .segmentClosed(let segment) = $0 { segment } else { nil } }
    }

    /// Waits for the compression of `count` segments on the utility queue.
    private func compressed(_ count: Int) async -> [TranscriptSegment] {
        for _ in 0..<200 {
            let done = recorded.compactMap { if case .segmentCompressed(let segment) = $0 { segment } else { nil } }
            if done.count >= count { return done.sorted { $0.index < $1.index } }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return []
    }

    private func output(_ records: [TranscriptFormat.Record]) -> Data {
        records.reduce(into: Data()) { data, record in
            if case .output(let bytes, _) = record { data.append(bytes) }
        }
    }

    // MARK: Format

    @Test func recordsRoundTripAndTheHeaderNamesTheVersion() throws {
        var bytes = TranscriptFormat.header(firstOffset: 4096)
        let at = Date(timeIntervalSince1970: 1_800_000_000.125)
        let records: [TranscriptFormat.Record] = [
            .size(TerminalSize(columns: 120, rows: 40), at: at),
            .output(Data("\u{1b}[31mкрасный ✳\u{1b}[0m\r\n".utf8), at: at),
            .gap(lostBytes: 77, reason: "the disk is full", at: at.addingTimeInterval(1)),
        ]
        for record in records { TranscriptFormat.append(record, to: &bytes) }
        #expect(Array(bytes[0..<4]) == Array("AIDT".utf8))
        let decoded = try TranscriptFormat.decode(Data(bytes))
        #expect(decoded.firstOffset == 4096)
        #expect(decoded.records == records)
        #expect(!decoded.hasCutTail)
    }

    @Test func aNewerFormatIsRefusedAndDamageIsReported() throws {
        var newer = TranscriptFormat.header(firstOffset: 0)
        newer[4] = 2
        #expect(throws: TranscriptFormat.Problem.newerFormat(2)) { try TranscriptFormat.decode(Data(newer)) }
        var damaged = TranscriptFormat.header(firstOffset: 0)
        damaged.append(contentsOf: [9, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        #expect(throws: TranscriptFormat.Problem.damaged(atByte: 16)) { try TranscriptFormat.decode(Data(damaged)) }
        #expect(throws: TranscriptFormat.Problem.notASegment) { try TranscriptFormat.decode(Data("text".utf8)) }
    }

    @Test func aRecordCutByACrashIsNotAnError() throws {
        var bytes = TranscriptFormat.header(firstOffset: 0)
        TranscriptFormat.append(.output(Data("whole".utf8), at: .now), to: &bytes)
        let whole = bytes.count
        TranscriptFormat.append(.output(Data("cut short".utf8), at: .now), to: &bytes)
        let decoded = try TranscriptFormat.decode(Data(bytes.prefix(bytes.count - 3)))
        #expect(decoded.hasCutTail)
        #expect(decoded.validBytes == whole)
        #expect(output(decoded.records) == Data("whole".utf8))
    }

    // MARK: Recorder

    @Test func outputIsRecordedInSegmentsForTheUserOnly() async throws {
        let policy = TranscriptPolicy(segmentBytes: 1000, flushInterval: .seconds(60), flushBytes: 300)
        let recorder = recorder(policy)
        recorder.recordSize(TerminalSize(columns: 80, rows: 24))
        var expected = Data()
        for line in 0..<100 {
            let bytes = Array("line \(line) — строка ✳\r\n".utf8)
            expected.append(contentsOf: bytes)
            recorder.record(bytes[...])
        }
        let final = recorder.finish()
        #expect(final.state == .complete)
        #expect(final.recordedBytes == Int64(expected.count))
        #expect(final.lostBytes == 0)

        let closed = closedSegments()
        #expect(closed.count == expected.count / 1000 + 1)
        // The segments follow each other without gaps.
        for (previous, next) in zip(closed, closed.dropFirst()) { #expect(previous.endOffset == next.firstOffset) }
        let segments = await compressed(closed.count)
        #expect(segments.count == closed.count)
        #expect(segments.allSatisfy { $0.isCompressed && $0.storedBytes > 0 })

        let loaded = TranscriptReader.load(segments: segments, in: directory, tailBytes: nil)
        #expect(loaded.problems.isEmpty)
        #expect(output(loaded.records) == expected)
        // Each segment starts with the terminal size, so a part replays alone.
        let second = try TranscriptReader.read(segments[1], in: directory).get()
        #expect(second.records.first == .size(TerminalSize(columns: 80, rows: 24), at: time.now().wall))

        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(files.allSatisfy { $0.hasSuffix(".aidt.lzfse") })
        for file in files {
            let mode =
                try FileManager.default.attributesOfItem(atPath: directory.appending(path: file).path)[
                    .posixPermissions] as? Int
            #expect(mode == 0o600, "\(file)")
        }
        let directoryMode = try FileManager.default.attributesOfItem(atPath: directory.path)[.posixPermissions] as? Int
        #expect(directoryMode == 0o700)
    }

    /// A run holds no descriptor between writes: 30 live runs must not take
    /// 30 of the app's 256 (the hook socket needs them; phase 05 perf-smoke).
    @Test func aRecordingHoldsNoDescriptorBetweenWrites() throws {
        // The paths of the process's open descriptors (other tests run in
        // parallel, so a count would not do): none may be a recording file.
        func openRecordingFiles() -> [String] {
            let numbers = ((try? FileManager.default.contentsOfDirectory(atPath: "/dev/fd")) ?? []).compactMap {
                Int32($0)
            }
            return numbers.compactMap { descriptor -> String? in
                var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
                guard fcntl(descriptor, F_GETPATH, &buffer) == 0 else { return nil }
                let path = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                return path.hasSuffix(TranscriptFormat.fileExtension) ? path : nil
            }
        }
        let recorders = (0..<10).map { _ in
            TranscriptRecorder(
                run: RunIdentity(session: SessionID(UUID()), run: RunID(UUID())),
                directory: directory.appending(path: UUID().uuidString), policy: TranscriptPolicy(flushBytes: 1),
                time: time)
        }
        for recorder in recorders { recorder.record(Array("output".utf8)[...]) }
        #expect(recorders.allSatisfy { $0.recording.recordedBytes == 6 })
        // This test's own folder: the recordings of the suite's other tests,
        // which run in parallel, all end in `сессия/run` too.
        #expect(openRecordingFiles().filter { $0.contains(base.lastPathComponent) }.isEmpty)
        for recorder in recorders { recorder.finish() }
    }

    /// Output waits in memory at most the flush interval.
    @Test func pendingOutputIsWrittenSoon() async throws {
        let recorder = recorder(TranscriptPolicy(flushInterval: .milliseconds(50), flushBytes: 1 << 20))
        recorder.record(Array("waiting".utf8)[...])
        let file = directory.appending(path: TranscriptSegment.fileName(index: 1))
        var size = 0
        for _ in 0..<100 where size <= TranscriptFormat.headerBytes {
            try await Task.sleep(for: .milliseconds(10))
            size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
        }
        #expect(size == TranscriptFormat.headerBytes + TranscriptFormat.recordHeadBytes + 7)
        #expect(recorder.recording.recordedBytes == 7)
        recorder.finish()
    }

    /// The delayed write reports the bytes recorded so far; once finished,
    /// the last event says every file is written and compressed.
    @Test func theRecordedBytesAreReportedAndTheEndComesLast() async throws {
        let recorder = recorder(
            TranscriptPolicy(segmentBytes: 10, flushInterval: .milliseconds(20), flushBytes: 1 << 20))
        recorder.record(Array("first output".utf8)[...])
        for _ in 0..<200 where !recorded.contains(where: { if case .recordingWritten = $0 { true } else { false } }) {
            try await Task.sleep(for: .milliseconds(10))
        }
        let written = RunRecording(state: .recording, recordedBytes: 12, changedAt: time.now().wall)
        #expect(recorded.contains(.recordingWritten(written)))
        recorder.record(Array("more".utf8)[...])
        recorder.finish()
        for _ in 0..<200 where recorded.last != .finished { try await Task.sleep(for: .milliseconds(10)) }
        #expect(recorded.last == .finished)
        #expect(recorded.filter { $0 == .finished }.count == 1)
        let compressed = recorded.compactMap { if case .segmentCompressed(let segment) = $0 { segment } else { nil } }
        #expect(compressed.map(\.index) == [1, 2])
        // Nothing reports a recording state after the final one.
        let states = recorded.compactMap { event -> RunRecording? in
            switch event {
            case .recordingChanged(let recording), .recordingWritten(let recording): recording
            default: nil
            }
        }
        #expect(states.last?.state == .complete)
    }

    /// Past the per-run limit the recording stops, says so in the file and
    /// counts what it did not record.
    @Test func theRunLimitStopsTheRecordingVisibly() async throws {
        let recorder = recorder(TranscriptPolicy(segmentBytes: 1 << 20, runLimitBytes: 100, flushBytes: 10))
        recorder.record(Array(repeating: UInt8(ascii: "a"), count: 80)[...])
        recorder.record(Array(repeating: UInt8(ascii: "b"), count: 50)[...])
        recorder.record(Array(repeating: UInt8(ascii: "c"), count: 30)[...])
        let final = recorder.finish()
        #expect(final.state == .stoppedAtLimit)
        #expect(final.recordedBytes == 80)
        #expect(final.lostBytes == 80)
        #expect(final.problem?.contains("limit") == true)
        #expect(recorded.contains(.recordingChanged(recorder.recording)))
        let segments = await compressed(1)
        let loaded = TranscriptReader.load(segments: segments, in: directory, tailBytes: nil)
        guard case .gap(let lost, let reason, _) = loaded.records.last else {
            Issue.record("no gap record: \(loaded.records)")
            return
        }
        #expect(lost == 50)
        #expect(reason.contains("limit"))
    }

    /// A directory the app may not write to: the run is not affected, the
    /// recording says it failed and counts the loss.
    @Test func aWriteThatIsDeniedFailsTheRecordingOnly() throws {
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: base.path)
        let recorder = recorder()
        recorder.record(Array("one".utf8)[...])
        recorder.record(Array("two".utf8)[...])
        let final = recorder.finish()
        #expect(final.state == .failed)
        #expect(final.lostBytes == 6)
        #expect(final.recordedBytes == 0)
        #expect(final.problem?.isEmpty == false)
        #expect(recorded.contains { if case .recordingChanged(let r) = $0 { r.state == .failed } else { false } })
    }

    // MARK: Reading in parts

    @Test func theNewestPartIsLoadedFirstAndAMissingSegmentIsReported() async throws {
        let recorder = recorder(TranscriptPolicy(segmentBytes: 100, flushInterval: .seconds(60), flushBytes: 50))
        for index in 0..<10 { recorder.record(Array(String(repeating: "\(index)", count: 100).utf8)[...]) }
        recorder.finish()
        let segments = await compressed(10)
        #expect(segments.count == 10)

        let tail = TranscriptReader.load(segments: segments, in: directory, tailBytes: 250)
        #expect(tail.startOffset == 700)
        #expect(tail.hasEarlierOutput)
        #expect(tail.totalOutputBytes == 1000)
        #expect(tail.loadedOutputBytes == 300)
        #expect(
            output(tail.records)
                == Data(
                    (String(repeating: "7", count: 100) + String(repeating: "8", count: 100)
                        + String(repeating: "9", count: 100)).utf8))

        try FileManager.default.removeItem(at: directory.appending(path: segments[8].compressedFileName))
        let gap = TranscriptReader.load(segments: segments, in: directory, tailBytes: 250)
        #expect(gap.problems == [.missingSegment(index: 9)])
        #expect(gap.loadedOutputBytes == 200)
    }

    /// The history pages through a run a terminal's scrollback at a time:
    /// every line is on a page, no page holds more lines than allowed, and
    /// each page starts with the grid its output was printed at.
    @Test func pagesCoverTheWholeRunAndEachFitsTheLimit() async throws {
        let recorder = recorder(TranscriptPolicy(segmentBytes: 50_000, flushInterval: .seconds(60)))
        recorder.recordSize(TerminalSize(columns: 80, rows: 24))
        for line in 1...12_000 {
            if line == 6000 { recorder.recordSize(TerminalSize(columns: 72, rows: 20)) }
            recorder.record(Array(String(format: "line-%05d\r\n", line).utf8)[...])
        }
        recorder.finish()
        let closed = closedSegments()
        let segments = await compressed(closed.count)
        #expect(segments.count == closed.count && segments.count > 2)
        let limit = TranscriptReader.PageLimit(lines: 2500, bytes: 4 << 20)

        func lines(_ page: TranscriptReader.Loaded) -> [String] {
            String(decoding: output(page.records), as: UTF8.self).split(separator: "\r\n").map(String.init)
        }
        var page = TranscriptReader.page(segments: segments, in: directory, endingAt: nil, limit: limit)
        #expect(!page.hasLaterOutput)
        #expect(lines(page).last == "line-12000")
        var seen = lines(page)
        var pages = 1
        while page.hasEarlierOutput {
            #expect(lines(page).count <= limit.lines)
            #expect(page.problems.isEmpty)
            if case .size = page.records.first {} else { Issue.record("page \(pages) does not start with a size") }
            page = TranscriptReader.page(segments: segments, in: directory, endingAt: page.startOffset, limit: limit)
            seen = lines(page) + seen
            pages += 1
        }
        #expect(seen == (1...12_000).map { String(format: "line-%05d", $0) })
        #expect(pages == 5)
        #expect(page.records.first == .size(TerminalSize(columns: 80, rows: 24), at: time.now().wall))

        // Forward again from the first page: the same lines, in order.
        var forward = lines(page)
        while page.hasLaterOutput {
            page = TranscriptReader.page(segments: segments, in: directory, startingAt: page.endOffset, limit: limit)
            #expect(lines(page).count <= limit.lines)
            forward += lines(page)
        }
        #expect(forward == seen)
        #expect(page.endOffset == page.totalOutputBytes)
        // The page after the resize starts at its grid.
        let late = TranscriptReader.page(segments: segments, in: directory, endingAt: nil, limit: limit)
        #expect(late.records.first == .size(TerminalSize(columns: 72, rows: 20), at: time.now().wall))
    }

    /// A moment of the timeline opens the page that ends with the output
    /// recorded by then (phase 08): only the segment holding the moment is read.
    @Test func aMomentFindsTheOutputRecordedByThen() async throws {
        let recorder = recorder(TranscriptPolicy(segmentBytes: 20, flushInterval: .seconds(60)))
        let start = time.now().wall
        var moments: [Date] = []
        for line in 1...10 {
            recorder.record(Array(String(format: "line-%02d\n", line).utf8)[...])
            moments.append(time.now().wall)
            time.advance(by: .seconds(10))
        }
        recorder.finish()
        let closed = closedSegments()
        let segments = await compressed(closed.count)
        #expect(segments.count > 2)
        #expect(TranscriptReader.offset(at: start.addingTimeInterval(-1), segments: segments, in: directory) == 0)
        #expect(TranscriptReader.offset(at: moments[0], segments: segments, in: directory) == 8)
        #expect(TranscriptReader.offset(at: moments[4].addingTimeInterval(5), segments: segments, in: directory) == 40)
        #expect(TranscriptReader.offset(at: .distantFuture, segments: segments, in: directory) == 80)
        let limit = TranscriptReader.PageLimit(lines: 2500, bytes: 4 << 20)
        let page = TranscriptReader.page(
            segments: segments, in: directory,
            endingAt: TranscriptReader.offset(at: moments[4], segments: segments, in: directory), limit: limit)
        #expect(String(decoding: output(page.records), as: UTF8.self).hasSuffix("line-05\n"))
        #expect(page.hasLaterOutput)
    }

    /// Output without line feeds (a program redrawing its screen) is paged
    /// by bytes.
    @Test func aPageOfOutputWithoutLinesStopsAtTheByteLimit() async throws {
        let recorder = recorder(TranscriptPolicy(flushInterval: .seconds(60)))
        for _ in 0..<100 { recorder.record(Array(String(repeating: "\u{1b}[H screen ", count: 10).utf8)[...]) }
        recorder.finish()
        let segments = await compressed(1)
        let limit = TranscriptReader.PageLimit(lines: 2500, bytes: 4000)
        let last = TranscriptReader.page(segments: segments, in: directory, endingAt: nil, limit: limit)
        #expect(last.loadedOutputBytes == 4000)
        #expect(last.endOffset == last.totalOutputBytes)
        let earlier = TranscriptReader.page(segments: segments, in: directory, endingAt: last.startOffset, limit: limit)
        #expect(earlier.endOffset == last.startOffset)
        #expect(earlier.loadedOutputBytes == 4000)
    }

    // MARK: After a crash

    /// The app ended while a run recorded: the open segment ends in a cut
    /// record. Reconciliation cuts it off, closes and compresses the
    /// segments and rebuilds their index from the files.
    @Test func reconciliationRepairsTheTailOfARunTheAppLost() async throws {
        let recorder = recorder(TranscriptPolicy(segmentBytes: 100, flushInterval: .seconds(60), flushBytes: 10))
        for index in 0..<3 { recorder.record(Array(String(repeating: "\(index)", count: 60).utf8)[...]) }
        recorder.flushNow()
        _ = await compressed(1)
        // Never finished: the app "crashed". Add half a record to the open file.
        let open = directory.appending(path: TranscriptSegment.fileName(index: 2))
        let handle = try FileHandle(forWritingTo: open)
        try handle.seekToEnd()
        var cut: [UInt8] = []
        TranscriptFormat.append(.output(Data("lost in the crash".utf8), at: .now), to: &cut)
        try handle.write(contentsOf: Data(cut.prefix(20)))
        try handle.close()

        let repaired = TranscriptArchive.reconcile(run: run, directory: directory, startedAt: time.now().wall)
        #expect(repaired.problems.isEmpty)
        #expect(repaired.cutBytes == 20)
        #expect(repaired.recordedBytes == 180)
        #expect(repaired.segments.map(\.index) == [1, 2])
        #expect(repaired.segments.allSatisfy { $0.isClosed && $0.isCompressed })
        let loaded = TranscriptReader.load(segments: repaired.segments, in: directory, tailBytes: nil)
        #expect(loaded.problems.isEmpty)
        #expect(loaded.loadedOutputBytes == 180)
        #expect(!FileManager.default.fileExists(atPath: open.path))
    }

    /// The app ended right after the recorder created a segment, before its
    /// first write: the empty file becomes an empty segment, not a problem.
    @Test func aSegmentCreatedJustBeforeTheEndIsEmptyNotDamaged() async throws {
        let recorder = recorder(TranscriptPolicy(segmentBytes: 100, flushInterval: .seconds(60), flushBytes: 10))
        recorder.record(Array(String(repeating: "x", count: 120).utf8)[...])
        _ = await compressed(1)
        // The "crash": segment 2 exists, its header never written.
        let empty = directory.appending(path: TranscriptSegment.fileName(index: 2))
        #expect(FileManager.default.createFile(atPath: empty.path, contents: Data()))

        let repaired = TranscriptArchive.reconcile(run: run, directory: directory, startedAt: time.now().wall)
        #expect(repaired.problems.isEmpty)
        #expect(repaired.segments.map(\.index) == [1, 2])
        #expect(repaired.segments.last?.firstOffset == 120)
        #expect(repaired.segments.last?.outputBytes == 0)
        #expect(repaired.recordedBytes == 120)
        let loaded = TranscriptReader.load(segments: repaired.segments, in: directory, tailBytes: nil)
        #expect(loaded.problems.isEmpty)
        #expect(loaded.loadedOutputBytes == 120)
    }

    @Test func storedBytesAndRemoval() async throws {
        let recorder = recorder()
        recorder.record(Array("some output".utf8)[...])
        recorder.finish()
        let segments = await compressed(1)
        #expect(TranscriptArchive.storedBytes(in: base) == segments.first?.storedBytes)
        try TranscriptArchive.remove(directory)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
        try TranscriptArchive.remove(directory)
    }
}

/// The recorder's events, from the threads it reports on.
private final class EventLog: Sendable {
    let events = Mutex<[TranscriptRecorder.Event]>([])
}

extension UUID {
    /// A UUID whose last group is `value`, for readable test IDs.
    fileprivate init(_ value: Int) {
        self.init(uuidString: String(format: "00000000-0000-0000-0000-%012X", value))!
    }
}
