import Foundation

/// What became of a run's terminal recording (phase 05).
///
/// The recording holds what the terminal received from the PTY: the
/// program's output, and the echo of typed text that the program or the
/// terminal driver prints (as on screen). The user's input itself is never
/// recorded, so text typed without echo, such as a password, is not in it.
/// A loss is never hidden: output that was not recorded is counted in
/// `lostBytes`, and a state other than `complete` says why.
public struct RunRecording: Hashable, Sendable, Codable {
    public enum State: String, Hashable, Sendable, Codable, CaseIterable {
        /// Nothing was recorded for this run (a run of an earlier version,
        /// recording off, or a launch that never started).
        case none
        /// The run is live and its output is being written.
        case recording
        /// The run ended and its whole output was written.
        case complete
        /// The app ended while the run was live: the recording stops where
        /// the app stopped, and the last moment of output (at most the flush
        /// interval) may be missing.
        case interrupted
        /// The run printed more than the per-run limit; the rest is not recorded.
        case stoppedAtLimit
        /// Writing failed (no permission, no space); the rest is not recorded.
        case failed
        /// The recording was deleted by a retention limit: the total limit or,
        /// since phase 11, the age limit (`removalReason` says which). One
        /// state for both, so a build before phase 11 still reads the row.
        case removedByLimit
    }

    public var state: State
    /// Output bytes in the recording.
    public var recordedBytes: Int64
    /// Output bytes the program printed that are not in the recording.
    public var lostBytes: Int64
    /// Why writing failed or what was removed, as shown to the user.
    public var problem: String?
    /// When the state last changed (UTC).
    public var changedAt: Date?

    public init(
        state: State = .none, recordedBytes: Int64 = 0, lostBytes: Int64 = 0, problem: String? = nil,
        changedAt: Date? = nil
    ) {
        self.state = state
        self.recordedBytes = recordedBytes
        self.lostBytes = lostBytes
        self.problem = problem
        self.changedAt = changedAt
    }

    /// The recording can still change: its files must not be touched.
    public var isActive: Bool { state == .recording }

    /// There is output to show.
    public var hasOutput: Bool { recordedBytes > 0 && state != .removedByLimit }

    /// The problem a recording removed to keep the total limit names.
    public static let removedByLimitProblem = "removed to keep the total recording limit"

    /// The problem a recording removed by the age limit names (phase 11).
    public static func removedByAgeProblem(days: Int) -> String {
        "\(removedByAgePrefix) \(days) days"
    }

    private static let removedByAgePrefix = "removed after the retention period of"

    /// Why a removed recording was removed; nil while it is not removed.
    public var removalReason: RemovalReason? {
        guard state == .removedByLimit else { return nil }
        return problem?.hasPrefix(Self.removedByAgePrefix) == true ? .age : .totalLimit
    }

    public enum RemovalReason: Hashable, Sendable {
        case totalLimit
        case age
    }
}

/// One file of a run's recording: `transcripts/<SessionID>/<RunID>/<name>`
/// (`AppPaths.transcriptDirectory(for:)`), compressed once closed.
///
/// Offsets count the run's output bytes from its start, so the segments of a
/// run follow each other without gaps; a lost range is a gap record inside a
/// segment (`TranscriptFormat`).
public struct TranscriptSegment: Hashable, Sendable, Codable {
    public let run: RunIdentity
    /// 1, 2, …: the order of the segments in the run.
    public let index: Int
    public let formatVersion: Int
    /// The run's output offset of the segment's first byte.
    public let firstOffset: Int64
    /// Output bytes in the segment.
    public var outputBytes: Int64
    /// The file's size on disk.
    public var storedBytes: Int64
    public var isClosed: Bool
    public var isCompressed: Bool
    public let startedAt: Date

    public init(
        run: RunIdentity, index: Int, formatVersion: Int = TranscriptFormat.version, firstOffset: Int64,
        outputBytes: Int64 = 0, storedBytes: Int64 = 0, isClosed: Bool = false, isCompressed: Bool = false,
        startedAt: Date
    ) {
        self.run = run
        self.index = index
        self.formatVersion = formatVersion
        self.firstOffset = firstOffset
        self.outputBytes = outputBytes
        self.storedBytes = storedBytes
        self.isClosed = isClosed
        self.isCompressed = isCompressed
        self.startedAt = startedAt
    }

    /// The offset after its last byte: the next segment's `firstOffset`.
    public var endOffset: Int64 { firstOffset + outputBytes }

    /// The raw file, written while the segment is open: `000001.aidt`.
    public var fileName: String { Self.fileName(index: index) }
    /// The compressed file of a closed segment: `000001.aidt.lzfse`.
    public var compressedFileName: String { fileName + TranscriptFormat.compressedSuffix }

    public static func fileName(index: Int) -> String {
        let digits = String(index)
        return String(repeating: "0", count: max(0, 6 - digits.count)) + digits + TranscriptFormat.fileExtension
    }
}
