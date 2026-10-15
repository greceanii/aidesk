import Foundation

/// Reads a run's recording for the history view, in parts (phase 05).
///
/// Only the newest part is loaded at first (`tailBytes` of output, whole
/// segments): the history of a long run is never read into memory at once.
/// Problems are reported next to what could be read, never hidden: a missing
/// or damaged segment leaves a gap, a newer format is not guessed at.
public enum TranscriptReader {
    public enum Problem: Error, Hashable, Sendable, CustomStringConvertible {
        /// The index names a segment whose file is gone.
        case missingSegment(index: Int)
        case unreadableSegment(index: Int, reason: String)
        /// The app crashed while writing: the segment ends in a cut record.
        case cutTail(index: Int)

        public var description: String {
            switch self {
            case .missingSegment(let index): "part \(index) of the recording is missing"
            case .unreadableSegment(let index, let reason): "part \(index) of the recording cannot be read (\(reason))"
            case .cutTail(let index): "part \(index) of the recording ends where the app stopped"
            }
        }
    }

    public struct Loaded: Hashable, Sendable {
        /// Records in order: output, terminal sizes and gaps.
        public var records: [TranscriptFormat.Record]
        /// The run's output offset of the first loaded byte; above zero when
        /// earlier output was not loaded.
        public var startOffset: Int64
        /// Every output byte the index knows about.
        public var totalOutputBytes: Int64
        public var problems: [Problem]

        public var loadedOutputBytes: Int64 {
            records.reduce(0) { total, record in
                if case .output(let data, _) = record { return total + Int64(data.count) }
                return total
            }
        }
        public var hasEarlierOutput: Bool { startOffset > 0 }
    }

    /// Loads the newest segments until they hold at least `tailBytes` of
    /// output (all of them when `tailBytes` is nil).
    public static func load(segments: [TranscriptSegment], in directory: URL, tailBytes: Int64?) -> Loaded {
        let ordered = segments.sorted { $0.index < $1.index }
        let total = ordered.last.map(\.endOffset) ?? 0
        var chosen: [TranscriptSegment] = []
        var output: Int64 = 0
        for segment in ordered.reversed() {
            chosen.insert(segment, at: 0)
            output += segment.outputBytes
            if let tailBytes, output >= tailBytes { break }
        }
        var loaded = Loaded(
            records: [], startOffset: chosen.first?.firstOffset ?? 0, totalOutputBytes: total, problems: [])
        for segment in chosen {
            switch read(segment, in: directory) {
            case .success(let decoded):
                loaded.records.append(contentsOf: decoded.records)
                if decoded.hasCutTail { loaded.problems.append(.cutTail(index: segment.index)) }
            case .failure(let problem):
                loaded.problems.append(problem)
            }
        }
        return loaded
    }

    /// One segment: the compressed file once closed, the raw one before.
    public static func read(_ segment: TranscriptSegment, in directory: URL) -> Result<
        TranscriptFormat.Decoded, Problem
    > {
        let packed = directory.appending(path: segment.compressedFileName)
        let raw = directory.appending(path: segment.fileName)
        let data: Data
        do {
            if FileManager.default.fileExists(atPath: packed.path) {
                data = try TranscriptFormat.decompress(Data(contentsOf: packed))
            } else if FileManager.default.fileExists(atPath: raw.path) {
                data = try Data(contentsOf: raw)
            } else {
                return .failure(.missingSegment(index: segment.index))
            }
        } catch {
            return .failure(.unreadableSegment(index: segment.index, reason: error.localizedDescription))
        }
        do {
            return .success(try TranscriptFormat.decode(data))
        } catch {
            return .failure(.unreadableSegment(index: segment.index, reason: error.description))
        }
    }
}
