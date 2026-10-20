/// Folders that tools generate or download (06.2): dependencies, builds,
/// caches and version control data.
///
/// The tree shows them, marked, and the user can expand them; the file
/// search and every bulk walk skip them (`UX.md`, "Files"). The list is by
/// folder name only and does not read `.gitignore` (Git is phase 07).
public enum GeneratedFolders {
    public static let names: Set<String> = [
        // Version control.
        ".git", ".hg", ".svn",
        // Dependencies.
        "node_modules", "vendor", "bower_components", "Pods", "Carthage", ".venv", "venv", "__pycache__",
        // Builds and caches.
        "build", "dist", "out", ".build", "DerivedData", ".next", ".nuxt", ".cache", ".parcel-cache", ".gradle",
        ".terraform", "coverage", ".phpunit.cache", ".swiftpm",
        // IDE state.
        ".idea", ".vscode", ".fleet",
    ]

    public static func contains(_ name: String) -> Bool {
        names.contains(name)
    }
}

/// Symbolic links to directories without endless trees (06.2).
///
/// The tree is lazy, so nothing loops by itself; a link that leads back is
/// shown as such and not expanded. The search does not follow links to
/// directories at all (`FileSearchIndex`).
public enum SymlinkCycle {
    /// Whether a link to `target` (a canonical path) leads back into the
    /// branch it is shown in: `branch` holds the canonical paths of the
    /// directories from the workspace's root down to the one listing the
    /// link. A link to one of them, or to a directory above one of them,
    /// would show that branch again inside itself.
    public static func isCycle(target: String, branch: [String]) -> Bool {
        let prefix = target.hasSuffix("/") ? target : target + "/"
        return branch.contains { $0 == target || $0.hasPrefix(prefix) }
    }
}
