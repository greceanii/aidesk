import Foundation

/// The file format of a terminal recording segment, version 1 (phase 05,
/// ADR-004).
///
/// All numbers are little-endian. A segment starts with a 16-byte header:
///
///     0  4  magic "AIDT"
///     4  2  format version (1)
///     6  2  reserved, 0
///     8  8  the run's output offset of the segment's first byte
///
/// then records, one after another, each with a 13-byte head:
///
///     0  1  kind: 1 output, 2 terminal size, 3 gap
///     1  4  payload length
///     5  8  time: milliseconds since 1970 (UTC)
///     13 …  payload
///
/// - output: the bytes exactly as the PTY delivered them to the terminal,
///   escape sequences and the echo of typed text included (never the input
///   written to the PTY);
/// - terminal size: columns and rows, 2 bytes each;
/// - gap: the number of output bytes that were not recorded (8 bytes), then
///   the reason in UTF-8.
///
/// A crash can leave a record cut short at the end of the open segment: the
/// reader stops before it and reports it, and reconciliation cuts it off. A
/// version above `version` is refused, never guessed at.
public enum TranscriptFormat {
    public static let version = 1
    public static let magic: [UInt8] = Array("AIDT".utf8)
    public static let headerBytes = 16
    public static let recordHeadBytes = 13
    public static let fileExtension = ".aidt"
    public static let compressedSuffix = ".lzfse"
    /// A record longer than this is damage, not output: the recorder writes
    /// at most one delivery of the engine (64 KiB) per record.
    public static let maximumPayloadBytes = 16 << 20

    public enum Record: Hashable, Sendable {
        case output(Data, at: Date)
        case size(TerminalSize, at: Date)
        case gap(lostBytes: Int64, reason: String, at: Date)

        public var time: Date {
            switch self {
            case .output(_, let at), .size(_, let at), .gap(_, _, let at): at
            }
        }
    }

    enum Kind: UInt8 {
        case output = 1
        case size = 2
        case gap = 3
    }

    // MARK: Writing

    public static func header(firstOffset: Int64) -> [UInt8] {
        var bytes = magic
        append(UInt16(version), to: &bytes)
        append(UInt16(0), to: &bytes)
        append(UInt64(max(0, firstOffset)), to: &bytes)
        return bytes
    }

    /// Appends the encoded record to `buffer`.
    public static func append(_ record: Record, to buffer: inout [UInt8]) {
        switch record {
        case .output(let data, let time):
            appendHead(.output, length: data.count, time: time, to: &buffer)
            buffer.append(contentsOf: data)
        case .size(let size, let time):
            appendHead(.size, length: 4, time: time, to: &buffer)
            append(UInt16(clamping: size.columns), to: &buffer)
            append(UInt16(clamping: size.rows), to: &buffer)
        case .gap(let lost, let reason, let time):
            let text = Array(reason.utf8.prefix(1024))
            appendHead(.gap, length: 8 + text.count, time: time, to: &buffer)
            append(UInt64(max(0, lost)), to: &buffer)
            buffer.append(contentsOf: text)
        }
    }

    /// Output bytes go straight from the engine's buffer into the record, without a `Data` in between.
    public static func appendOutput(_ bytes: ArraySlice<UInt8>, at time: Date, to buffer: inout [UInt8]) {
        appendHead(.output, length: bytes.count, time: time, to: &buffer)
        buffer.append(contentsOf: bytes)
    }

    private static func appendHead(_ kind: Kind, length: Int, time: Date, to buffer: inout [UInt8]) {
        buffer.append(kind.rawValue)
        append(UInt32(clamping: length), to: &buffer)
        append(UInt64(bitPattern: Int64((time.timeIntervalSince1970 * 1000).rounded())), to: &buffer)
    }

    private static func append<T: FixedWidthInteger>(_ value: T, to buffer: inout [UInt8]) {
        withUnsafeBytes(of: value.littleEndian) { buffer.append(contentsOf: $0) }
    }

    // MARK: Reading

    public enum Problem: Error, Hashable, Sendable, CustomStringConvertible {
        case notASegment
        /// Written by a newer AIDesk: not read, never rewritten.
        case newerFormat(Int)
        /// A record that cannot be: an unknown kind, an impossible length.
        case damaged(atByte: Int)

        public var description: String {
            switch self {
            case .notASegment: "not a recording file"
            case .newerFormat(let version): "written by a newer AIDesk (format \(version))"
            case .damaged(let offset): "damaged at byte \(offset)"
            }
        }
    }

    /// What a segment file holds.
    public struct Decoded: Hashable, Sendable {
        public var firstOffset: Int64
        public var records: [Record]
        /// Where the complete records end: a crash may leave a cut record after it.
        public var validBytes: Int
        /// A record was cut short at the end of the file.
        public var hasCutTail: Bool

        public var outputBytes: Int64 {
            records.reduce(0) { total, record in
                if case .output(let data, _) = record { return total + Int64(data.count) }
                return total
            }
        }
    }

    /// A file shorter than a header that starts like one, or an empty one: the
    /// recorder created it, and the app ended before its first write (the
    /// header comes with it) was whole.
    public static func isCutHeader(_ data: Data) -> Bool {
        // Magic, version and the reserved bytes; the offset that follows is not known.
        data.count < headerBytes && data.elementsEqual(header(firstOffset: 0).prefix(min(data.count, 8)))
    }

    /// Reads a whole segment. A cut record at the end is not an error
    /// (`hasCutTail`); anything else that does not fit the format is.
    public static func decode(_ data: Data) throws(Problem) -> Decoded {
        let bytes = [UInt8](data)
        guard bytes.count >= headerBytes, Array(bytes[0..<4]) == magic else { throw .notASegment }
        let fileVersion = Int(read(UInt16.self, bytes, at: 4))
        guard fileVersion <= version else { throw .newerFormat(fileVersion) }
        guard fileVersion >= 1 else { throw .notASegment }
        let firstOffset = Int64(clamping: read(UInt64.self, bytes, at: 8))
        var records: [Record] = []
        var position = headerBytes
        var cut = false
        while position < bytes.count {
            guard bytes.count - position >= recordHeadBytes else {
                cut = true
                break
            }
            guard let kind = Kind(rawValue: bytes[position]) else { throw .damaged(atByte: position) }
            let length = Int(read(UInt32.self, bytes, at: position + 1))
            guard length <= maximumPayloadBytes else { throw .damaged(atByte: position) }
            let milliseconds = Int64(bitPattern: read(UInt64.self, bytes, at: position + 5))
            let time = Date(timeIntervalSince1970: Double(milliseconds) / 1000)
            let start = position + recordHeadBytes
            guard bytes.count - start >= length else {
                cut = true
                break
            }
            let payload = bytes[start..<start + length]
            switch kind {
            case .output:
                records.append(.output(Data(payload), at: time))
            case .size:
                guard length == 4 else { throw .damaged(atByte: position) }
                let columns = Int(read(UInt16.self, bytes, at: start))
                let rows = Int(read(UInt16.self, bytes, at: start + 2))
                records.append(.size(TerminalSize(columns: columns, rows: rows), at: time))
            case .gap:
                guard length >= 8 else { throw .damaged(atByte: position) }
                let lost = Int64(clamping: read(UInt64.self, bytes, at: start))
                let reason = String(decoding: bytes[(start + 8)..<(start + length)], as: UTF8.self)
                records.append(.gap(lostBytes: lost, reason: reason, at: time))
            }
            position = start + length
        }
        return Decoded(firstOffset: firstOffset, records: records, validBytes: position, hasCutTail: cut)
    }

    private static func read<T: FixedWidthInteger>(_ type: T.Type, _ bytes: [UInt8], at offset: Int) -> T {
        var value = T.zero
        withUnsafeMutableBytes(of: &value) { raw in
            raw.copyBytes(from: bytes[offset..<offset + MemoryLayout<T>.size])
        }
        return T(littleEndian: value)
    }

    // MARK: Compression

    /// A closed segment is compressed with LZFSE (Foundation; terminal output
    /// shrinks several times). The compressed file holds the same bytes.
    public static func compress(_ data: Data) throws -> Data {
        // The bridged result is autoreleased; the pool frees it with the call.
        try autoreleasepool { try (data as NSData).compressed(using: .lzfse) as Data }
    }

    public static func decompress(_ data: Data) throws -> Data {
        try autoreleasepool { try (data as NSData).decompressed(using: .lzfse) as Data }
    }
}
