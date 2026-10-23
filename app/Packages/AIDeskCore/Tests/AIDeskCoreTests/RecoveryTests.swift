import AIDeskCore
import AIDeskTestSupport
import Foundation
import Synchronization
import Testing

/// Drafts of the editor (phase 10, 10.7, ADR-013).
@Suite final class DraftStoreTests {
    private let base: URL
    private let store: DraftStore
    private let workspace: WorkspaceID = SequentialIDSource().makeID()

    init() throws {
        base = try FixturePaths.makeTemporaryDirectory(named: "drafts ✳")
        store = DraftStore(folder: base.appending(path: "drafts", directoryHint: .isDirectory))
    }

    deinit {
        try? FileManager.default.removeItem(at: base)
    }

    private func draft(_ text: String, path: String = "/work/проект/src/a b.php") -> EditorDraft {
        EditorDraft(
            workspace: workspace, canonicalPath: path, openedPath: path, text: text,
            base: FileVersion(
                size: 12, modificationDate: Date(timeIntervalSince1970: 1_792_000_000), inode: 7, device: 3),
            digest: ContentDigest(Data("hello world\n".utf8)), savedAt: Date(timeIntervalSince1970: 1_792_000_100))
    }

    @Test func aDraftRoundTripsForTheUserOnlyAndItsNameHoldsNoPath() throws {
        let saved = draft("Привет 👋\r\nline two")
        try store.write(saved)
        try store.write(draft("newer"))
        let all = store.all()
        #expect(all.count == 1)
        #expect(all.first?.text == "newer")
        #expect(all.first?.key == DocumentKey(workspace: workspace, canonicalPath: saved.canonicalPath))
        #expect(all.first?.baseVersion == saved.baseVersion)
        #expect(all.first?.digest == ContentDigest(Data("hello world\n".utf8)))
        let url = store.url(for: saved.key!)
        #expect(!url.lastPathComponent.contains("php"))
        let folder = try FileManager.default.attributesOfItem(atPath: store.folder.path)
        let file = try FileManager.default.attributesOfItem(atPath: url.path)
        #expect((folder[.posixPermissions] as? Int) == 0o700)
        #expect((file[.posixPermissions] as? Int) == 0o600)
        store.remove(saved.key!)
        #expect(store.all().isEmpty)
    }

    /// A crash in the middle of a write leaves the previous draft and a
    /// temporary file. A listing leaves the temporary file (it may be a
    /// write under way); the launch's clean-up removes it.
    @Test func aWriteCutByACrashKeepsThePreviousDraft() throws {
        let saved = draft("kept")
        try store.write(saved)
        let half = store.url(for: saved.key!).path + ".ABCD1234.tmp"
        FileManager.default.createFile(atPath: half, contents: Data("{\"format\":1,\"workspa".utf8))
        #expect(store.all().map(\.text) == ["kept"])
        #expect(FileManager.default.fileExists(atPath: half), "a listing removes no write under way")
        store.removeLeftovers()
        #expect(!FileManager.default.fileExists(atPath: half))
        #expect(store.all().map(\.text) == ["kept"])
    }

    /// The base version compares equal to the file's own, nanoseconds
    /// included, and the file's format comes back for a deleted file.
    @Test func aDraftKeepsTheExactVersionAndTheFormatOfItsFile() throws {
        let file = base.appending(path: "exact.txt")
        try Data("exact\r\n".utf8).write(to: file)
        var times = [
            timespec(tv_sec: 1_792_000_000, tv_nsec: 123_456_789),
            timespec(tv_sec: 1_792_000_000, tv_nsec: 123_456_789),
        ]
        #expect(utimensat(AT_FDCWD, file.path, &times, 0) == 0)
        let files = LocalFileWorkspace(workspace: workspace, root: base.path)
        let read = try files.read(file.path, limit: 1024)
        let format = TextFileFormat(encoding: .utf16LittleEndian, lineEnding: .crlf)
        try store.write(
            EditorDraft(
                workspace: workspace, canonicalPath: file.path, openedPath: file.path, text: "x", base: read.version,
                digest: read.digest, format: format, savedAt: Date()))
        let restored = try #require(store.all().first)
        #expect(restored.baseVersion == read.version)
        #expect(restored.textFormat == format)
        #expect(draft("no format").textFormat == nil)
    }

    @Test func aDamagedOrNewerDraftIsSkippedAndLeftInPlace() throws {
        try store.write(draft("good", path: "/work/a"))
        var newer = draft("from a newer AIDesk", path: "/work/b")
        newer.format = EditorDraft.currentFormat + 1
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .deferredToDate
        try encoder.encode(newer).write(to: store.url(for: newer.key!))
        let damaged = store.folder.appending(path: "damaged.json")
        try Data("not json".utf8).write(to: damaged)
        #expect(store.all().map(\.text) == ["good"])
        #expect(FileManager.default.fileExists(atPath: damaged.path))
        #expect(FileManager.default.fileExists(atPath: store.url(for: newer.key!).path))
    }

    @Test func aDraftThatCannotBeWrittenSaysWhy() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: base.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: base.path) }
        #expect(throws: FileProblem.self) { try store.write(draft("x")) }
    }
}

/// A full disk (phase 10, 10.6) on a small disk image of its own, never the
/// real disk: every writer fails visibly and leaves what was there.
@Suite(.serialized) final class DiskFullTests {
    private let volume: SmallVolume
    private let ids = SequentialIDSource()
    private let time = ManualTimeSource()

    init() throws {
        volume = try SmallVolume(megabytes: 4)
    }

    @Test func aSaveOnAFullDiskFailsAndLeavesTheFile() throws {
        let files = LocalFileWorkspace(workspace: ids.makeID(), root: volume.mountPoint.path)
        let path = volume.mountPoint.appending(path: "a.php").path
        try Data("<?php echo 1;\n".utf8).write(to: URL(filePath: path))
        let read = try files.read(path, limit: 1 << 20)
        try volume.fill()
        let big = Data(repeating: 0x41, count: 256 * 1024)
        do {
            _ = try files.write(big, to: path, expected: read.version, digest: read.digest)
            Issue.record("a write to a full disk succeeded")
        } catch {
            #expect(error.description.contains("space"), "\(error.description)")
        }
        #expect(try Data(contentsOf: URL(filePath: path)) == Data("<?php echo 1;\n".utf8))
        let names = try FileManager.default.contentsOfDirectory(atPath: volume.mountPoint.path)
        #expect(!names.contains { $0.hasSuffix(".tmp") }, "no temporary file is left: \(names)")
    }

    @Test func aDraftOnAFullDiskFailsAndKeepsThePreviousOne() throws {
        let store = DraftStore(folder: volume.mountPoint.appending(path: "drafts"))
        let workspace: WorkspaceID = ids.makeID()
        func draft(_ text: String) -> EditorDraft {
            EditorDraft(
                workspace: workspace, canonicalPath: "/w/a", openedPath: "/w/a", text: text,
                base: FileVersion(size: 1, modificationDate: Date(), inode: 1, device: 1),
                digest: ContentDigest(Data()), savedAt: Date())
        }
        try store.write(draft("first"))
        try volume.fill()
        #expect(throws: FileProblem.self) { try store.write(draft(String(repeating: "x", count: 512 * 1024))) }
        #expect(store.all().map(\.text) == ["first"])
    }

    @Test func aRecordingOnAFullDiskFailsVisiblyAndCountsWhatIsLost() throws {
        let directory = volume.mountPoint.appending(path: "transcripts/s/r", directoryHint: .isDirectory)
        let events = Mutex<[TranscriptRecorder.Event]>([])
        let recorder = TranscriptRecorder(
            run: RunIdentity(session: ids.makeID(), run: ids.makeID()), directory: directory,
            policy: TranscriptPolicy(segmentBytes: 1 << 20, flushInterval: .seconds(60), flushBytes: 1024), time: time
        ) { event in events.withLock { $0.append(event) } }
        recorder.record(Array(repeating: 0x41, count: 2048)[...])
        try volume.fill()
        for _ in 0..<64 { recorder.record(Array(repeating: 0x42, count: 64 * 1024)[...]) }
        let final = recorder.finish()
        #expect(final.state == .failed)
        #expect(final.lostBytes > 0)
        #expect(final.problem?.isEmpty == false)
        #expect(
            events.withLock { $0 }.contains {
                if case .recordingChanged(let r) = $0 { r.state == .failed } else { false }
            })
    }
}

/// The diagnostics export (phase 10, 10.9) keeps no path or token, whatever
/// a value it is given holds.
struct DiagnosticReportTests {
    @Test func pathsAndTokensNeverReachTheText() {
        let home = "/Users/someone"
        let report = DiagnosticReport(
            createdAt: Date(timeIntervalSince1970: 1_792_000_000),
            sections: [
                .init(
                    title: "Versions",
                    items: [
                        .init(name: "AIDesk", value: "0.1.0 (1), Release"),
                        .init(name: "macOS", value: "Version 15.7.4 (Build 24G517)"),
                    ]),
                .init(
                    title: "Problems",
                    items: [
                        .init(
                            name: "store", value: "/Users/someone/Library/Application Support/x/metadata.sqlite: full"),
                        .init(name: "cli", value: "~/.local/bin/claude not found"),
                        .init(name: "hook", value: "refused sk-ant-api03-abcdefghijklmnop and ghp_0123456789abcdef"),
                        .init(name: "aws", value: "AKIAABCDEFGHIJKLMNOP xoxb-1234567890-abc"),
                        .init(name: "jwt", value: "eyJhbGciOi.eyJzdWIiOi.c2lnbmF0dXJl"),
                        .init(name: "header", value: "Authorization: Bearer abc.def password=hunter2"),
                        .init(name: "hex", value: String(repeating: "0123456789abcdef", count: 3)),
                    ]),
            ], homeDirectory: home)
        let text = report.text
        for leak in [
            "someone", "Library", "metadata.sqlite", ".local", "sk-ant", "abcdefghijklmnop", "ghp_", "AKIA", "xoxb",
            "eyJ", "hunter2", "0123456789abcdef0123",
        ] {
            #expect(!text.contains(leak), "\(leak) in \(text)")
        }
        #expect(text.contains("AIDesk: 0.1.0 (1), Release"))
        #expect(text.contains("macOS: Version 15.7.4 (Build 24G517)"))
        #expect(text.contains("[Problems]"))
        #expect(text.contains("no terminal output"))
    }
}
