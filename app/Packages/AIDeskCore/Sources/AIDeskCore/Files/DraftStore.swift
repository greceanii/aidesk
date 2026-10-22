import Darwin
import Foundation

/// The unwritten text of one open file (phase 10, ADR-013): what saving as
/// you type could not write yet — the seconds before the next autosave, a
/// conflict with another program's change, a failed write.
///
/// It is kept in AIDesk's data, never next to the file, with the version of
/// the file the text was based on, so a restore after a crash can tell
/// whether the file changed meanwhile (then it is a conflict).
public struct EditorDraft: Codable, Hashable, Sendable {
    /// The layout of the file; a newer one is skipped, never misread.
    public static let currentFormat = 1

    public var format: Int
    public var workspace: String
    public var canonicalPath: String
    /// The path the document was opened from (a link keeps its name).
    public var openedPath: String
    public var text: String
    public var baseSize: Int64
    public var baseModificationDate: Date
    public var baseInode: UInt64
    public var baseDevice: Int64
    /// The digest of the bytes the text was based on, in hexadecimal.
    public var baseDigest: String
    public var savedAt: Date

    public init(
        workspace: WorkspaceID, canonicalPath: String, openedPath: String, text: String, base: FileVersion,
        digest: ContentDigest, savedAt: Date
    ) {
        format = Self.currentFormat
        self.workspace = workspace.description
        self.canonicalPath = canonicalPath
        self.openedPath = openedPath
        self.text = text
        baseSize = base.size
        baseModificationDate = base.modificationDate
        baseInode = base.inode
        baseDevice = base.device
        baseDigest = digest.description
        self.savedAt = savedAt
    }

    public var key: DocumentKey? {
        WorkspaceID(workspace).map { DocumentKey(workspace: $0, canonicalPath: canonicalPath) }
    }

    public var baseVersion: FileVersion {
        FileVersion(size: baseSize, modificationDate: baseModificationDate, inode: baseInode, device: baseDevice)
    }

    public var digest: ContentDigest? {
        UInt64(baseDigest, radix: 16).map(ContentDigest.init(value:))
    }
}

/// The drafts of every open file, one small JSON file each in
/// `<data root>/drafts/` (0700, files 0600), written atomically: a crash in
/// the middle of a write leaves the previous draft (ADR-013).
///
/// The calls block on the file system; the app runs them off the main thread.
public struct DraftStore: Sendable {
    public let folder: URL

    public init(folder: URL) {
        self.folder = folder
    }

    /// The draft file of a document: a digest of its workspace and path, so
    /// the name holds no part of the path.
    public func url(for key: DocumentKey) -> URL {
        let name = ContentDigest(Data("\(key.workspace)\u{0}\(key.canonicalPath)".utf8)).description
        return folder.appending(path: "\(name).json", directoryHint: .notDirectory)
    }

    /// Writes the draft over the previous one.
    public func write(_ draft: EditorDraft) throws(FileProblem) {
        guard let key = draft.key else { throw FileProblem.failed(path: folder.path, reason: "no workspace") }
        let data: Data
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            data = try encoder.encode(draft)
        } catch {
            throw FileProblem.failed(path: folder.path, reason: "\(error)")
        }
        try makeFolder()
        let target = url(for: key).path
        let temporary = target + ".\(UUID().uuidString.prefix(8)).tmp"
        let descriptor = open(temporary, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw FileProblem.from(errno: errno, path: folder.path) }
        var renamed = false
        defer { if !renamed { unlink(temporary) } }
        let failure: Int32? = data.withUnsafeBytes { raw in
            defer { close(descriptor) }
            var written = 0
            while written < raw.count {
                let count = Darwin.write(descriptor, raw.baseAddress! + written, raw.count - written)
                if count < 0 {
                    if errno == EINTR { continue }
                    return errno
                }
                written += count
            }
            return fsync(descriptor) == 0 ? nil : errno
        }
        if let failure { throw FileProblem.from(errno: failure, path: folder.path) }
        guard rename(temporary, target) == 0 else { throw FileProblem.from(errno: errno, path: folder.path) }
        renamed = true
    }

    /// Removes the draft of a document; none is nothing to do.
    public func remove(_ key: DocumentKey) {
        unlink(url(for: key).path)
    }

    /// Every readable draft. A damaged file or one of a newer format is
    /// skipped and left in place; a write cut by a crash left only its
    /// temporary file, which is removed.
    public func all() -> [EditorDraft] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var drafts: [EditorDraft] = []
        for name in names.sorted() {
            let path = folder.appending(path: name).path
            if name.hasSuffix(".tmp") {
                unlink(path)
                continue
            }
            guard name.hasSuffix(".json"), let data = FileManager.default.contents(atPath: path),
                let draft = try? decoder.decode(EditorDraft.self, from: data),
                draft.format <= EditorDraft.currentFormat,
                draft.key != nil
            else { continue }
            drafts.append(draft)
        }
        return drafts
    }

    private func makeFolder() throws(FileProblem) {
        if mkdir(folder.path, 0o700) != 0 && errno != EEXIST {
            throw FileProblem.from(errno: errno, path: folder.path)
        }
    }
}
