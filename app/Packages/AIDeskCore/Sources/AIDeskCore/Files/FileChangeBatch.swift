import Foundation

/// What a burst of file system events means for what the window shows
/// (06.8).
///
/// The watcher collects the changed paths of a short moment and asks this
/// once: only directories the tree has listed are read again, only open
/// documents are checked, and the file search's index is dropped when a
/// name it lists may have changed (it is built again at the next search). A
/// storm of thousands of events in one folder therefore costs one listing of
/// that folder.
public struct FileChangeBatch: Equatable, Sendable {
    /// Listed directories to read again.
    public var directories: Set<String> = []
    /// Open documents (canonical paths) whose file may have changed.
    public var documents: Set<String> = []
    /// A file the search lists may have been created, removed or renamed.
    public var searchIndexIsStale = false

    public init() {}

    /// - Parameters:
    ///   - changedPaths: canonical paths the system reported, files or directories.
    ///   - namesChanged: the paths among them that were created, removed or
    ///     renamed; nil when that is not known. A change of a file's content
    ///     alone keeps its name in the search's index.
    ///   - mustRescan: the system dropped events (`kFSEventStreamEventFlagMustScanSubDirs`):
    ///     every listed directory and every document is checked.
    ///   - listed: canonical paths of the directories the tree has listed.
    ///   - documents: canonical paths of the open documents.
    ///   - searchRoot: the canonical folder the search indexes; a change
    ///     outside it or inside a generated folder keeps its index. Nil
    ///     counts every path.
    public static func make(
        changedPaths: some Sequence<String>, namesChanged: Set<String>? = nil, mustRescan: Bool, listed: Set<String>,
        documents: Set<String>, searchRoot: String? = nil
    ) -> FileChangeBatch {
        var batch = FileChangeBatch()
        if mustRescan {
            batch.directories = listed
            batch.documents = documents
            batch.searchIndexIsStale = true
            return batch
        }
        // A document whose folder, or a folder above it, was renamed or
        // replaced is checked too: the system reports only that folder.
        var documentsBelow: [String: [String]] = [:]
        for document in documents {
            var folder = (document as NSString).deletingLastPathComponent
            while folder.count > 1 {
                documentsBelow[folder, default: []].append(document)
                folder = (folder as NSString).deletingLastPathComponent
            }
        }
        for path in changedPaths {
            let parent = (path as NSString).deletingLastPathComponent
            if listed.contains(parent) { batch.directories.insert(parent) }
            if listed.contains(path) { batch.directories.insert(path) }
            if documents.contains(path) { batch.documents.insert(path) }
            if let below = documentsBelow[path] { batch.documents.formUnion(below) }
            if !batch.searchIndexIsStale, namesChanged?.contains(path) ?? true, isSearched(path, in: searchRoot) {
                batch.searchIndexIsStale = true
            }
        }
        return batch
    }

    /// Whether the search's index can hold `path`: it is in `root`, and no
    /// folder above it is a generated one, which the index skips. The item
    /// itself counts even with such a name: it may be a file.
    private static func isSearched(_ path: String, in root: String?) -> Bool {
        guard let root else { return true }
        guard let relative = LocalFileWorkspace.relativePath(path, in: root) else { return false }
        return !relative.split(separator: "/").dropLast().contains { GeneratedFolders.contains(String($0)) }
    }

    public var isEmpty: Bool { directories.isEmpty && documents.isEmpty && !searchIndexIsStale }
}
