import Darwin
import Foundation

/// File work on recordings that is not the live writing: compression,
/// reconciliation after a crash, sizes and deletion (phase 05).
///
/// The database keeps an index of the segments (`TranscriptSegment`); the
/// files are the recording itself. Nothing here deletes a recording unless
/// asked to (`remove`): the quota and the user's "Delete" decide that.
public enum TranscriptArchive {
    public enum Problem: Error, Hashable, Sendable, CustomStringConvertible {
        case unreadable(String)
        case writeFailed(String)

        public var description: String {
            switch self {
            case .unreadable(let reason): "the recording could not be read: \(reason)"
            case .writeFailed(let reason): "the recording could not be written: \(reason)"
            }
        }
    }

    /// Replaces the raw file of a closed segment with its LZFSE copy. The raw
    /// file is removed only after the copy was written and read back.
    @discardableResult
    public static func compress(_ segment: TranscriptSegment, in directory: URL) throws(Problem) -> TranscriptSegment {
        let raw = directory.appending(path: segment.fileName)
        let compressed = directory.appending(path: segment.compressedFileName)
        let data: Data
        do {
            data = try Data(contentsOf: raw)
        } catch {
            throw .unreadable(error.localizedDescription)
        }
        let packed: Data
        do {
            packed = try TranscriptFormat.compress(data)
            guard try TranscriptFormat.decompress(packed) == data else { throw Problem.writeFailed("check failed") }
        } catch {
            throw .writeFailed("compression: \(error.localizedDescription)")
        }
        try writeProtected(packed, to: compressed)
        unlink(raw.path)
        var result = segment
        result.isCompressed = true
        result.storedBytes = Int64(packed.count)
        return result
    }

    /// What reconciliation found in a run's directory.
    public struct Reconciled: Hashable, Sendable {
        public var segments: [TranscriptSegment]
        /// Output bytes in the files.
        public var recordedBytes: Int64
        /// Bytes of records cut short by the crash, removed from the files.
        public var cutBytes: Int
        public var problems: [String]
    }

    /// A run that was live when the app ended: its files are the truth. A
    /// record cut short at the end of a file is cut off, every segment is
    /// closed and compressed, and the index is rebuilt from the files.
    /// A segment created just before the end, before its header was written,
    /// holds no output: it gets its header and is an empty segment.
    public static func reconcile(run: RunIdentity, directory: URL, startedAt: Date) -> Reconciled {
        var result = Reconciled(segments: [], recordedBytes: 0, cutBytes: 0, problems: [])
        // The segments follow each other: where the next one starts.
        var nextOffset: Int64 = 0
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        let indexes = Set(
            names.compactMap { name -> Int? in
                guard
                    name.hasSuffix(TranscriptFormat.fileExtension) || name.hasSuffix(TranscriptFormat.compressedSuffix)
                else { return nil }
                return Int(name.prefix { $0.isNumber })
            }
        ).sorted()
        for index in indexes {
            let raw = directory.appending(path: TranscriptSegment.fileName(index: index))
            let packed = directory.appending(
                path: TranscriptSegment.fileName(index: index) + TranscriptFormat.compressedSuffix)
            do {
                var data: Data
                let isCompressed: Bool
                if FileManager.default.fileExists(atPath: packed.path),
                    let unpacked = try? TranscriptFormat.decompress(Data(contentsOf: packed))
                {
                    // Compressed and checked before the raw file went; a raw file
                    // still there is the same bytes.
                    data = unpacked
                    isCompressed = true
                    unlink(raw.path)
                } else {
                    data = try Data(contentsOf: raw)
                    isCompressed = false
                }
                if !isCompressed, TranscriptFormat.isCutHeader(data) {
                    data = Data(TranscriptFormat.header(firstOffset: nextOffset))
                    try writeProtected(data, to: raw)
                }
                let decoded = try TranscriptFormat.decode(data)
                if decoded.hasCutTail && !isCompressed {
                    result.cutBytes += data.count - decoded.validBytes
                    try truncateFile(raw, to: decoded.validBytes)
                }
                let first = decoded.records.first?.time ?? startedAt
                var segment = TranscriptSegment(
                    run: run, index: index, firstOffset: decoded.firstOffset, outputBytes: decoded.outputBytes,
                    storedBytes: Int64(isCompressed ? fileSize(packed) : Int64(decoded.validBytes)), isClosed: true,
                    isCompressed: isCompressed, startedAt: first)
                if !isCompressed, let compressed = try? compress(segment, in: directory) { segment = compressed }
                result.segments.append(segment)
                result.recordedBytes += segment.outputBytes
                nextOffset = segment.endOffset
            } catch {
                result.problems.append("segment \(index): \(error)")
            }
        }
        return result
    }

    /// Bytes on disk under `directory` (a run's, a session's or all recordings).
    public static func storedBytes(in directory: URL) -> Int64 {
        guard
            let files = FileManager.default.enumerator(
                at: directory, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
        else { return 0 }
        var total: Int64 = 0
        for case let url as URL in files {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true { total += Int64(values?.fileSize ?? 0) }
        }
        return total
    }

    /// Deletes a recording directory (a run's or a session's). Missing is fine.
    public static func remove(_ directory: URL) throws(Problem) {
        do {
            try FileManager.default.removeItem(at: directory)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return
        } catch {
            throw .writeFailed(error.localizedDescription)
        }
    }

    // MARK: Helpers

    /// Writes through a temporary file created for the user only, then renames it.
    static func writeProtected(_ data: Data, to url: URL) throws(Problem) {
        let temporary = url.deletingLastPathComponent().appending(path: ".\(url.lastPathComponent).tmp")
        unlink(temporary.path)
        let descriptor = open(temporary.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw .writeFailed(String(cString: strerror(errno))) }
        let written = data.withUnsafeBytes { bytes -> Bool in
            guard var pointer = bytes.baseAddress else { return true }
            var remaining = bytes.count
            while remaining > 0 {
                let count = write(descriptor, pointer, remaining)
                if count < 0 {
                    if errno == EINTR { continue }
                    return false
                }
                remaining -= count
                pointer += count
            }
            return true
        }
        let reason = written ? nil : String(cString: strerror(errno))
        close(descriptor)
        guard written, rename(temporary.path, url.path) == 0 else {
            let failure = reason ?? String(cString: strerror(errno))
            unlink(temporary.path)
            throw .writeFailed(failure)
        }
    }

    private static func truncateFile(_ url: URL, to length: Int) throws(Problem) {
        guard truncate(url.path, off_t(length)) == 0 else { throw .writeFailed(String(cString: strerror(errno))) }
    }

    private static func fileSize(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }
}
