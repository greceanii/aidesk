import Darwin
import Foundation

/// The files of a workspace on the local disk (phase 06).
///
/// Every call is synchronous and touches only the paths it is given: the
/// tree lists one directory at a time, a document reads one file. Callers
/// run the calls off the main thread.
public struct LocalFileWorkspace: FileWorkspace {
    public let workspace: WorkspaceID
    public let root: String

    /// - Parameter root: the workspace's folder; its canonical path is used,
    ///   so `/tmp` and `/private/tmp` name the same workspace.
    public init(workspace: WorkspaceID, root: String) {
        self.workspace = workspace
        self.root = Self.canonicalPath(root) ?? root
    }

    // MARK: Paths

    /// The path with every symbolic link resolved, or nil when it does not exist.
    public static func canonicalPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// Where `path` really is now: every link resolved as far as anything
    /// exists. A file that is gone is named in its real folder, since a save
    /// would create it there.
    public static func realLocation(of path: String) -> String {
        if let resolved = canonicalPath(path) { return resolved }
        let parent = (path as NSString).deletingLastPathComponent
        guard !parent.isEmpty, parent != path else { return path }
        return join(realLocation(of: parent), (path as NSString).lastPathComponent)
    }

    /// `path` relative to `root` ("src/a.php"), or nil when it is outside it.
    public static func relativePath(_ path: String, in root: String) -> String? {
        if path == root { return "" }
        let prefix = root.hasSuffix("/") ? root : root + "/"
        return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : nil
    }

    /// `child` inside `directory`.
    public static func join(_ directory: String, _ child: String) -> String {
        directory.hasSuffix("/") ? directory + child : directory + "/" + child
    }

    // MARK: Listing

    public func entries(in directory: String) throws(FileProblem) -> [FileEntry] {
        guard let stream = opendir(directory) else { throw FileProblem.from(errno: errno, path: directory) }
        defer { closedir(stream) }
        var entries: [FileEntry] = []
        while let record = readdir(stream) {
            let name = Self.name(of: record)
            // Finder's own file is never shown, as in the IDE.
            if name == "." || name == ".." || name == ".DS_Store" { continue }
            entries.append(Self.entry(named: name, in: directory))
        }
        return entries.sorted(by: Self.finderOrder)
    }

    /// Directories first, then names as Finder sorts them ("file2" before "file10").
    static func finderOrder(_ lhs: FileEntry, _ rhs: FileEntry) -> Bool {
        if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
        return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }

    private static func name(of record: UnsafeMutablePointer<dirent>) -> String {
        let length = Int(record.pointee.d_namlen)
        return withUnsafeBytes(of: record.pointee.d_name) { raw in
            String(decoding: raw.prefix(length), as: UTF8.self)
        }
    }

    private static func entry(named name: String, in directory: String) -> FileEntry {
        let path = join(directory, name)
        var info = stat()
        guard lstat(path, &info) == 0 else {
            return FileEntry(
                name: name, path: path, kind: .other, isSymbolicLink: false, target: nil, isGenerated: false)
        }
        let isLink = info.st_mode & S_IFMT == S_IFLNK
        var target: String?
        var kind = Self.kind(of: info.st_mode)
        if isLink {
            target = canonicalPath(path)
            var resolved = stat()
            kind = target != nil && stat(path, &resolved) == 0 ? Self.kind(of: resolved.st_mode) : .other
        }
        return FileEntry(
            name: name, path: path, kind: kind, isSymbolicLink: isLink, target: target,
            isGenerated: kind == .directory && GeneratedFolders.contains(name))
    }

    private static func kind(of mode: mode_t) -> FileEntry.Kind {
        switch mode & S_IFMT {
        case S_IFDIR: .directory
        case S_IFREG: .file
        default: .other
        }
    }

    // MARK: Reading

    public func read(_ path: String, limit: Int) throws(FileProblem) -> FileSnapshot {
        // Non-blocking: a named pipe opens at once and is refused below,
        // instead of waiting for a program to write into it. A regular
        // file reads the same.
        let descriptor = open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK)
        guard descriptor >= 0 else { throw FileProblem.from(errno: errno, path: path) }
        defer { close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { throw FileProblem.from(errno: errno, path: path) }
        guard info.st_mode & S_IFMT == S_IFREG else { throw FileProblem.notAFile(path: path) }
        let wanted = Int(min(Int64(limit), Int64(info.st_size)))
        var data = Data(count: wanted)
        var total = 0
        let failure: Int32? = data.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return nil }
            while total < wanted {
                let count = Darwin.read(descriptor, base + total, wanted - total)
                if count < 0 {
                    if errno == EINTR { continue }
                    return errno
                }
                if count == 0 { break }
                total += count
            }
            return nil
        }
        if let failure { throw FileProblem.from(errno: failure, path: path) }
        data.count = total
        return FileSnapshot(data: data, version: Self.version(info), digest: ContentDigest(data))
    }

    public func version(of path: String) throws(FileProblem) -> FileVersion? {
        var info = stat()
        guard stat(path, &info) == 0 else {
            if errno == ENOENT { return nil }
            throw FileProblem.from(errno: errno, path: path)
        }
        return Self.version(info)
    }

    /// The version of a file now; nil when it is gone or cannot be read.
    public static func version(at path: String) -> FileVersion? {
        var info = stat()
        return stat(path, &info) == 0 ? version(info) : nil
    }

    static func version(_ info: stat) -> FileVersion {
        let seconds = Double(info.st_mtimespec.tv_sec) + Double(info.st_mtimespec.tv_nsec) / 1_000_000_000
        return FileVersion(
            size: Int64(info.st_size), modificationDate: Date(timeIntervalSince1970: seconds),
            inode: UInt64(info.st_ino), device: Int64(info.st_dev))
    }

    // MARK: Saving

    /// Writes a temporary file next to the target and renames it over the
    /// target (06.5). The temporary file gets the target's permissions and
    /// extended attributes. The version is checked before the write and
    /// again right before the rename; any failure removes the temporary
    /// file and leaves the target untouched (06.10).
    ///
    /// A hard-linked file gets a new inode, as with the IDE's safe write.
    public func write(_ data: Data, to path: String, expected: FileVersion?, digest: ContentDigest?)
        throws(FileProblem) -> FileVersion
    {
        try checkUnchanged(path, expected: expected, digest: digest)
        let directory = (path as NSString).deletingLastPathComponent
        let name = (path as NSString).lastPathComponent
        let temporary = Self.join(directory, ".\(name).aidesk-\(UUID().uuidString.prefix(8)).tmp")
        var current = stat()
        let existing = stat(path, &current) == 0
        let mode = existing ? current.st_mode & 0o7777 : 0o644
        let descriptor = open(temporary, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, mode)
        guard descriptor >= 0 else { throw FileProblem.from(errno: errno, path: directory) }
        var keepTemporary = false
        defer {
            if !keepTemporary { unlink(temporary) }
        }
        do {
            defer { close(descriptor) }
            if existing {
                // Permissions, ACL and extended attributes of the original.
                _ = copyfile(path, temporary, nil, copyfile_flags_t(COPYFILE_SECURITY | COPYFILE_XATTR))
            }
            try Self.writeAll(data, to: descriptor, path: temporary)
            guard fsync(descriptor) == 0 else { throw FileProblem.from(errno: errno, path: temporary) }
        }
        // A program may have written the file while the copy was written.
        try checkUnchanged(path, expected: expected, digest: digest)
        guard rename(temporary, path) == 0 else { throw FileProblem.from(errno: errno, path: path) }
        keepTemporary = true
        Self.syncDirectory(directory)
        guard let version = try version(of: path) else { throw FileProblem.missing(path: path) }
        return version
    }

    /// Whether a path is the temporary file of a save (`write`), which lives
    /// for a moment next to its target: the watcher's reports of it are no
    /// change of the folder.
    public static func isSaveTemporary(_ path: String) -> Bool {
        let name = (path as NSString).lastPathComponent
        return name.hasPrefix(".") && name.hasSuffix(".tmp") && name.contains(".aidesk-")
    }

    /// Throws `changedOnDisk` unless the file is the one that was read: the
    /// same version, or the same bytes under a new date or inode.
    private func checkUnchanged(_ path: String, expected: FileVersion?, digest: ContentDigest?) throws(FileProblem) {
        let current = try version(of: path)
        guard let expected else {
            // Creating a file: another program must not have made one meanwhile.
            if current != nil { throw FileProblem.changedOnDisk(current: current) }
            return
        }
        guard let current else { throw FileProblem.missing(path: path) }
        if current == expected { return }
        if let digest, current.size == expected.size,
            let snapshot = try? read(path, limit: Int(current.size)), snapshot.digest == digest
        {
            return
        }
        throw FileProblem.changedOnDisk(current: current)
    }

    /// Writes every byte, again after an interrupted call (the drafts use it too).
    static func writeAll(_ data: Data, to descriptor: Int32, path: String) throws(FileProblem) {
        let failure: Int32? = data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return nil }
            var written = 0
            while written < raw.count {
                let count = Darwin.write(descriptor, base + written, raw.count - written)
                if count < 0 {
                    if errno == EINTR { continue }
                    return errno
                }
                written += count
            }
            return nil
        }
        if let failure { throw FileProblem.from(errno: failure, path: path) }
    }

    /// Makes the rename itself durable; a failure here changes nothing.
    static func syncDirectory(_ directory: String) {
        let descriptor = open(directory, O_RDONLY | O_CLOEXEC)
        guard descriptor >= 0 else { return }
        fsync(descriptor)
        close(descriptor)
    }
}
