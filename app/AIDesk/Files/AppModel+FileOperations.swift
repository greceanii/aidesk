import AIDeskCore
import Foundation

/// The file tree's New File…, New Folder…, Rename…, Delete… and Copy
/// Path/Reference… (phase 11, the user's list before the beta day; the
/// prototype's P1). Nothing here touches Git; a deleted item goes to the
/// Trash, and an open file is written first: text that could not be written
/// stops the rename or the delete.
extension AppModel {
    /// Asks for a new file or folder in `path` (a file's folder when a file was clicked).
    func requestNewItem(folder: Bool, at path: String, isDirectory: Bool) {
        let target = isDirectory ? path : (path as NSString).deletingLastPathComponent
        shell.fileRequest = FileRequest(kind: folder ? .newFolder : .newFile, path: target, isDirectory: true)
    }

    func requestRename(_ path: String, isDirectory: Bool) {
        shell.fileRequest = FileRequest(kind: .rename, path: path, isDirectory: isDirectory)
    }

    func requestDelete(_ path: String, isDirectory: Bool) {
        shell.fileRequest = FileRequest(
            kind: .delete, path: path, isDirectory: isDirectory,
            itemCount: isDirectory ? FileOperations.itemCount(of: path) : nil)
    }

    /// The forms of a path for Copy Path/Reference…, from the shown workspace's folder.
    func pathReferences(of path: String, isDirectory: Bool) -> PathReferences {
        PathReferences(path: path, isDirectory: isDirectory, projectRoot: fileTree?.root ?? path)
    }

    /// Makes the item asked for; a new file opens in the editor.
    func createItem(_ request: FileRequest, named name: String) {
        do throws(FileProblem) {
            let made =
                request.kind == .newFolder
                ? try FileOperations.createFolder(named: name, in: request.path)
                : try FileOperations.createFile(named: name, in: request.path)
            reveal(made)
            if request.kind == .newFile { openFile(made) }
        } catch {
            shell.fileActionProblem = error.description
        }
    }

    /// Renames in place; an open file is written first and its tab follows.
    func renameItem(_ request: FileRequest, to name: String) {
        let root = canonical(request.path)
        Task {
            let open = await flushedDocuments(at: request.path)
            guard !stoppedByUnsavedText(in: open, of: request) else { return }
            do throws(FileProblem) {
                let renamed = try FileOperations.rename(request.path, to: name)
                let reopen = open.compactMap { document -> String? in
                    guard let rest = LocalFileWorkspace.relativePath(document.key.canonicalPath, in: root)
                    else { return nil }
                    return rest.isEmpty ? renamed : LocalFileWorkspace.join(renamed, rest)
                }
                for document in open { documents.close(document) }
                reveal(renamed)
                for path in reopen { openFile(path) }
                updateWatchedFolders()
            } catch {
                shell.fileActionProblem = error.description
            }
        }
    }

    /// Moves to the Trash; open files of it are written first and closed.
    /// The Trash would keep only the disk's version: text that could not be
    /// written (a conflict, a failed write) keeps file and tab.
    func trashItem(_ request: FileRequest) {
        Task {
            let open = await flushedDocuments(at: request.path)
            guard !stoppedByUnsavedText(in: open, of: request) else { return }
            do throws(FileProblem) {
                try FileOperations.moveToTrash(request.path, trash: trash)
                for document in open { documents.close(document) }
                refreshTree(around: request.path)
                updateWatchedFolders()
            } catch {
                shell.fileActionProblem = error.description
            }
        }
    }

    /// ⇧⌘C in the tree: the selected row's absolute path.
    func copySelectedPath() {
        guard let path = fileTree?.selection else { return }
        FileActions.copy(path)
    }

    // MARK: Private

    /// True, and the user is told, when an open document still has unwritten text.
    private func stoppedByUnsavedText(in open: [TextDocument], of request: FileRequest) -> Bool {
        guard open.contains(where: \.isDirty) else { return false }
        shell.fileActionProblem =
            "\((request.path as NSString).lastPathComponent) has changes that could not be saved: "
            + "save or revert them first."
        return true
    }

    /// The open documents at `path` or inside it, after what they had waiting was written.
    private func flushedDocuments(at path: String) async -> [TextDocument] {
        let root = canonical(path)
        let open = documents.documents.values.filter {
            $0.key.canonicalPath == root || $0.key.canonicalPath.hasPrefix(root + "/")
        }
        for document in open { _ = await document.saveBeforeFileAction() }
        return Array(open)
    }

    /// The tree lists the item's folder again at once (the watcher would,
    /// a moment later), opens the folders down to it and selects it.
    private func reveal(_ path: String) {
        guard let tree = fileTree else { return }
        tree.reveal(path)
    }

    private func refreshTree(around path: String) {
        guard let tree = fileTree else { return }
        tree.refresh(canonicalFolders: [canonical((path as NSString).deletingLastPathComponent)])
    }

    private func canonical(_ path: String) -> String {
        LocalFileWorkspace.canonicalPath(path) ?? path
    }
}
