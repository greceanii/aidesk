import Foundation

/// A tiny disk of its own for the "disk full" tests (phase 10): a disk
/// image in a temporary folder, attached without showing in Finder, filled
/// on request and detached at the end. The real disk is never filled.
public final class SmallVolume {
    /// Where the volume is mounted.
    public let mountPoint: URL
    private let container: URL

    /// Makes and attaches a volume of `megabytes` (HFS+).
    public init(megabytes: Int = 4) throws {
        container = try FixturePaths.makeTemporaryDirectory(named: "volume")
        mountPoint = container.appending(path: "mount", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)
        let image = container.appending(path: "small.dmg").path
        try Self.hdiutil([
            "create", "-size", "\(megabytes)m", "-fs", "HFS+", "-volname", "AIDeskFull", "-layout", "NONE", image,
        ])
        try Self.hdiutil(["attach", image, "-nobrowse", "-noautoopen", "-noverify", "-mountpoint", mountPoint.path])
    }

    deinit {
        try? Self.hdiutil(["detach", mountPoint.path, "-force"])
        try? FileManager.default.removeItem(at: container)
    }

    /// Fills the volume until a write fails for lack of space; `leaving`
    /// bytes are freed again afterwards (a small file still fits).
    public func fill(leaving bytes: Int = 0) throws {
        let filler = mountPoint.appending(path: "filler").path
        guard
            let handle = FileHandle(forWritingAtPath: filler)
                ?? {
                    FileManager.default.createFile(atPath: filler, contents: nil)
                    return FileHandle(forWritingAtPath: filler)
                }()
        else { throw VolumeError(message: "no filler file") }
        for size in [64 * 1024, 4096, 512, 1] {
            let chunk = Data(count: size)
            while (try? handle.write(contentsOf: chunk)) != nil {}
        }
        if bytes > 0 {
            let size = try handle.seekToEnd()
            try handle.truncate(atOffset: size - UInt64(min(UInt64(bytes), size)))
        }
        try handle.close()
    }

    /// The free space the file system reports.
    public var freeBytes: Int64 {
        let values = try? mountPoint.resourceValues(forKeys: [.volumeAvailableCapacityKey])
        return Int64(values?.volumeAvailableCapacity ?? -1)
    }

    public struct VolumeError: Error, CustomStringConvertible {
        public let message: String
        public var description: String { message }
    }

    private static func hdiutil(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/hdiutil")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let text = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            throw VolumeError(message: "hdiutil \(arguments.first ?? "") failed: \(text)")
        }
    }
}
