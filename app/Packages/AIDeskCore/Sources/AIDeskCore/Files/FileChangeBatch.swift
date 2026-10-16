import Foundation

/// What a burst of file system events means for what the window shows
/// (06.8).
///
/// The watcher collects the changed paths of a short moment and asks this
/// once: only directories the tree has listed are read again, only open
/// documents are checked, and the file search's index is dropped (it is
/// built again at the next search). A storm of thousands of events in one
/// folder therefore costs one listing of that folder.
public struct FileChangeBatch: Equatable, Sendable {
    /// Listed directories to read again.
    public var directories: Set<String> = []
    /// Open documents (canonical paths) whose file may have changed.
    public var documents: Set<String> = []
    /// Any change makes the search's index stale.
    public var searchIndexIsStale = false

    public init() {}

    /// - Parameters:
    ///   - changedPaths: canonical paths the system reported, files or directories.
    ///   - mustRescan: the system dropped events (`kFSEventStreamEventFlagMustScanSubDirs`):
    ///     every listed directory and every document is checked.
    ///   - listed: canonical paths of the directories the tree has listed.
    ///   - documents: canonical paths of the open documents.
    public static func make(
        changedPaths: some Sequence<String>, mustRescan: Bool, listed: Set<String>, documents: Set<String>
    ) -> FileChangeBatch {
        var batch = FileChangeBatch()
        if mustRescan {
            batch.directories = listed
            batch.documents = documents
            batch.searchIndexIsStale = true
            return batch
        }
        // A document whose folder was renamed or replaced is checked too.
        let documentsByFolder = Dictionary(grouping: documents) { ($0 as NSString).deletingLastPathComponent }
        for path in changedPaths {
            batch.searchIndexIsStale = true
            let parent = (path as NSString).deletingLastPathComponent
            if listed.contains(parent) { batch.directories.insert(parent) }
            if listed.contains(path) { batch.directories.insert(path) }
            if documents.contains(path) { batch.documents.insert(path) }
            if let inFolder = documentsByFolder[path] { batch.documents.formUnion(inFolder) }
        }
        return batch
    }

    public var isEmpty: Bool { directories.isEmpty && documents.isEmpty && !searchIndexIsStale }
}
