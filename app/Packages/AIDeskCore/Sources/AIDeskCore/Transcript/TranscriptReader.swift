import Foundation

/// Reads a run's recording for the history view, in parts (phase 05).
///
/// The history shows a run a page at a time (`page`): the lines a terminal's
/// scrollback can hold, read from the segments that hold them, so neither the
/// terminal nor memory loses what the user pages to. `load` reads whole
/// segments (tests, checks). Problems are reported next to what could be
/// read, never hidden: a missing or damaged segment leaves a gap, a newer
/// format is not guessed at.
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
        /// The offset after the last loaded byte; below the total when later
        /// output was not loaded.
        public var endOffset: Int64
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
        public var hasLaterOutput: Bool { endOffset < totalOutputBytes }
    }

    /// The most one page holds: line feeds and output bytes. Lines keep the
    /// page inside the terminal's scrollback; bytes bound memory and the
    /// replay of output with few line feeds (a program that redraws its screen).
    public struct PageLimit: Hashable, Sendable {
        public var lines: Int
        public var bytes: Int64

        public init(lines: Int, bytes: Int64) {
            self.lines = max(1, lines)
            self.bytes = max(1, bytes)
        }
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
            records: [], startOffset: chosen.first?.firstOffset ?? 0, endOffset: total, totalOutputBytes: total,
            problems: [])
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

    // MARK: Pages

    /// The page that ends at `end` (the newest output when nil): back from
    /// there over at most `limit`, starting at the start of a line when it can.
    public static func page(
        segments: [TranscriptSegment], in directory: URL, endingAt end: Int64?, limit: PageLimit
    ) -> Loaded {
        let ordered = segments.sorted { $0.index < $1.index }
        let total = ordered.last.map(\.endOffset) ?? 0
        let end = min(max(end ?? total, 0), total)
        // The segments that can hold the page, newest first, down to one that
        // starts a whole limit before the end.
        var chosen: [TranscriptSegment] = []
        for segment in ordered.reversed()
        where segment.firstOffset < end || (end == total && segment.firstOffset == end) {
            chosen.insert(segment, at: 0)
            if segment.firstOffset <= end - limit.bytes { break }
        }
        let (output, problems) = read(chosen, in: directory)
        let floor = max(end - limit.bytes, 0)
        let start = pageStart(output, end: end, floor: floor, lines: limit.lines)
        return Loaded(
            records: records(output, from: start, to: end, total: total), startOffset: start, endOffset: end,
            totalOutputBytes: total, problems: problems)
    }

    /// The page that starts at `start`: forward from there over at most
    /// `limit`, ending at the end of a line when it can.
    public static func page(
        segments: [TranscriptSegment], in directory: URL, startingAt start: Int64, limit: PageLimit
    ) -> Loaded {
        let ordered = segments.sorted { $0.index < $1.index }
        let total = ordered.last.map(\.endOffset) ?? 0
        let start = min(max(start, 0), total)
        let ceiling = min(start + limit.bytes, total)
        let chosen = ordered.filter {
            ($0.endOffset > start || $0.firstOffset >= start) && ($0.firstOffset < ceiling || ceiling == total)
        }
        let (output, problems) = read(chosen, in: directory)
        let end = pageEnd(output, start: start, ceiling: ceiling, total: total, lines: limit.lines)
        return Loaded(
            records: records(output, from: start, to: end, total: total), startOffset: start, endOffset: end,
            totalOutputBytes: total, problems: problems)
    }

    /// The output offset just after the last output recorded at or before
    /// `date`: where a page that shows the run up to that moment ends (phase
    /// 08, a timeline event opened in the history). 0 when the run printed
    /// nothing by then. Only the segment that holds the moment is read: each
    /// segment's start time narrows it down.
    public static func offset(at date: Date, segments: [TranscriptSegment], in directory: URL) -> Int64 {
        let ordered = segments.sorted { $0.index < $1.index }
        guard let segment = ordered.last(where: { $0.startedAt <= date }) else { return 0 }
        guard case .success(let decoded) = read(segment, in: directory) else { return segment.firstOffset }
        var offset = decoded.firstOffset
        var end = decoded.firstOffset
        for record in decoded.records {
            guard case .output(let data, let time) = record else { continue }
            offset += Int64(data.count)
            if time <= date { end = offset } else { break }
        }
        return end
    }

    /// A record with the run's output offset where it happened.
    private struct Placed {
        let record: TranscriptFormat.Record
        let offset: Int64
    }

    private static let lineFeed = UInt8(ascii: "\n")

    /// The records of the segments, in order, each with its offset.
    private static func read(_ segments: [TranscriptSegment], in directory: URL) -> ([Placed], [Problem]) {
        var placed: [Placed] = []
        var problems: [Problem] = []
        for segment in segments {
            switch read(segment, in: directory) {
            case .success(let decoded):
                var offset = decoded.firstOffset
                for record in decoded.records {
                    placed.append(Placed(record: record, offset: offset))
                    if case .output(let data, _) = record { offset += Int64(data.count) }
                }
                if decoded.hasCutTail { problems.append(.cutTail(index: segment.index)) }
            case .failure(let problem):
                problems.append(problem)
            }
        }
        return (placed, problems)
    }

    /// Back from `end`: just after the line feed that would be one line too
    /// many; at `floor` (the byte limit) the start of the first whole line
    /// after it, unless the output there has no line feed at all.
    private static func pageStart(_ placed: [Placed], end: Int64, floor: Int64, lines limit: Int) -> Int64 {
        var lines = 0
        var earliestLine: Int64?
        for item in placed.reversed() {
            guard case .output(let data, _) = item.record, item.offset < end else { continue }
            let upper = Int(min(item.offset + Int64(data.count), end) - item.offset)
            let lower = Int(max(floor - item.offset, 0))
            let found = data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> Int64? in
                var index = upper - 1
                while index >= lower {
                    if bytes[index] == lineFeed {
                        let lineStart = item.offset + Int64(index) + 1
                        lines += 1
                        if lines > limit { return lineStart }
                        if lineStart < end { earliestLine = lineStart }
                    }
                    index -= 1
                }
                return nil
            }
            if let found { return found }
            if item.offset <= floor { break }
        }
        return floor == 0 ? 0 : earliestLine ?? floor
    }

    /// Forward from `start`: just after the last line feed the page may hold;
    /// at `ceiling` (the byte limit) the end of the last whole line before it,
    /// unless the output there has no line feed at all.
    private static func pageEnd(_ placed: [Placed], start: Int64, ceiling: Int64, total: Int64, lines limit: Int)
        -> Int64
    {
        var lines = 0
        var lastLineEnd: Int64?
        for item in placed {
            guard case .output(let data, _) = item.record else { continue }
            if item.offset >= ceiling { break }
            let lower = Int(max(start - item.offset, 0))
            let upper = Int(min(item.offset + Int64(data.count), ceiling) - item.offset)
            guard lower < upper else { continue }
            let found = data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> Int64? in
                for index in lower..<upper where bytes[index] == lineFeed {
                    let lineEnd = item.offset + Int64(index) + 1
                    lines += 1
                    if lines >= limit { return lineEnd }
                    lastLineEnd = lineEnd
                }
                return nil
            }
            if let found { return found }
        }
        return ceiling == total ? total : lastLineEnd ?? ceiling
    }

    /// The records of `start..<end`: output cut to the range, then the sizes
    /// and gaps inside it, after the grid in effect at `start`, so a page
    /// replays at the size it was printed at. A size or gap right at `end`
    /// belongs to the next page, except on the last one.
    private static func records(_ placed: [Placed], from start: Int64, to end: Int64, total: Int64)
        -> [TranscriptFormat.Record]
    {
        var result: [TranscriptFormat.Record] = []
        var sizeAtStart: TranscriptFormat.Record?
        for item in placed {
            switch item.record {
            case .output(let data, let time):
                let lower = max(start, item.offset)
                let upper = min(end, item.offset + Int64(data.count))
                guard lower < upper else { continue }
                let from = data.startIndex + Int(lower - item.offset)
                result.append(.output(data.subdata(in: from..<from + Int(upper - lower)), at: time))
            case .size, .gap:
                if item.offset < start {
                    if case .size = item.record { sizeAtStart = item.record }
                } else if item.offset < end || end == total {
                    result.append(item.record)
                }
            }
        }
        if let sizeAtStart { result.insert(sizeAtStart, at: 0) }
        return result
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
