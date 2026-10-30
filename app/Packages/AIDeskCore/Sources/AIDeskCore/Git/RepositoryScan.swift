import Foundation

/// The repositories inside a project's folder (phase 11, the user's list
/// before the beta day; the prototype's P2.A): the folder itself and its
/// first levels, each folder with a `.git` entry — a repository's folder or
/// a linked worktree's file. Git is not run; a folder is read with
/// `readdir` and each entry looked at with `lstat`.
///
/// Hidden folders, symbolic links and the folders tools generate
/// (`node_modules`, `vendor`, build output) are not entered: they hold no
/// repository of the user's, and some hold many thousands of entries.
public enum RepositoryScan {
    /// Folders never entered, besides hidden ones.
    public static let skippedNames: Set<String> = [
        "node_modules", "vendor", "build", "dist", "out", "target", "DerivedData", "Pods", "Carthage",
        "bower_components", "__pycache__", "venv",
    ]

    /// The folders with a `.git` entry: `root` when it has one, then those
    /// down to `depth` levels below it, in the order of their paths. A
    /// folder with more than `entryLimit` entries is not read further.
    public static func folders(in root: String, depth: Int = 2, entryLimit: Int = 2_000) -> [String] {
        var found: [String] = []
        if hasGitEntry(root) { found.append(root) }
        var level = [root]
        for _ in 0..<max(depth, 0) {
            var next: [String] = []
            for folder in level {
                for child in subfolders(of: folder, entryLimit: entryLimit) {
                    if hasGitEntry(child) { found.append(child) }
                    next.append(child)
                }
            }
            level = next
        }
        let rest = found.dropFirst(found.first == root ? 1 : 0).sorted()
        return (found.first == root ? [root] : []) + rest
    }

    /// Whether `folder` has a `.git` entry of its own (a folder or a file).
    public static func hasGitEntry(_ folder: String) -> Bool {
        var info = stat()
        return lstat(LocalFileWorkspace.join(folder, ".git"), &info) == 0
    }

    private static func subfolders(of folder: String, entryLimit: Int) -> [String] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder), names.count <= entryLimit
        else { return [] }
        return names.sorted().compactMap { name in
            guard !name.hasPrefix("."), !skippedNames.contains(name) else { return nil }
            let path = LocalFileWorkspace.join(folder, name)
            var info = stat()
            // `lstat`: a symbolic link to a folder is not followed.
            guard lstat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else { return nil }
            return path
        }
    }
}
