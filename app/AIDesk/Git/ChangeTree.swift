import AIDeskCore
import Foundation
import Observation

/// The Changes tab grouped by directory (phase 15, `UX.md`, "Git"): each
/// group's files under their folders. A chain of folders with one child
/// folder each and no file is one node ("src/Orders"); folders come before
/// the files of a level, each sorted by name.
struct ChangeTree: Equatable {
    struct Folder: Equatable {
        /// The folder's path from the work tree's root, its key for folding.
        var path: String
        /// What the row says: the joined chain, "src/Orders".
        var name: String
        var folders: [Folder] = []
        var files: [GitChange] = []

        /// Every change under this folder.
        var count: Int { files.count + folders.reduce(0) { $0 + $1.count } }
    }

    /// A row as drawn: a folder or a change, at its depth.
    enum Row: Equatable, Identifiable {
        case folder(Folder, depth: Int)
        case change(GitChange, depth: Int)

        var id: String {
            switch self {
            case .folder(let folder, _): "folder:" + folder.path
            case .change(let change, _): "change:" + change.path
            }
        }
    }

    /// The root: its files are the changes at the top of the work tree.
    let root: Folder

    init(_ changes: [GitChange]) {
        var root = Folder(path: "", name: "")
        for change in changes {
            let parts = change.path.split(separator: "/").map(String.init).dropLast()
            Self.insert(change, at: Array(parts), into: &root)
        }
        self.root = Self.joined(Self.sorted(root))
    }

    /// The rows of the tree; a folder in `folded` hides what is under it.
    func rows(folded: Set<String> = []) -> [Row] {
        var rows: [Row] = []
        func add(_ folder: Folder, depth: Int) {
            for child in folder.folders {
                rows.append(.folder(child, depth: depth))
                if !folded.contains(child.path) { add(child, depth: depth + 1) }
            }
            rows += folder.files.map { .change($0, depth: depth) }
        }
        add(root, depth: 0)
        return rows
    }

    private static func insert(_ change: GitChange, at parts: [String], into folder: inout Folder) {
        guard let first = parts.first else {
            folder.files.append(change)
            return
        }
        let path = folder.path.isEmpty ? first : folder.path + "/" + first
        if let index = folder.folders.firstIndex(where: { $0.path == path }) {
            insert(change, at: Array(parts.dropFirst()), into: &folder.folders[index])
        } else {
            var child = Folder(path: path, name: first)
            insert(change, at: Array(parts.dropFirst()), into: &child)
            folder.folders.append(child)
        }
    }

    private static func sorted(_ folder: Folder) -> Folder {
        var folder = folder
        folder.folders = folder.folders.map(sorted).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        folder.files.sort { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
        return folder
    }

    /// Joins each chain of single folders below the root into one node.
    private static func joined(_ folder: Folder) -> Folder {
        var folder = folder
        folder.folders = folder.folders.map { child in
            var child = child
            while child.files.isEmpty, child.folders.count == 1, let only = child.folders.first {
                child = Folder(
                    path: only.path, name: child.name + "/" + only.name, folders: only.folders, files: only.files)
            }
            return joined(child)
        }
        return folder
    }
}

/// Which projects show their changes grouped by directory, kept for the
/// user (phase 15): View Options → Group By → Directory, off by default.
@MainActor
@Observable
final class ChangesGrouping {
    static let key = "changesGroupedByDirectory"
    @ObservationIgnored private let store: (any PreferenceStore)?
    private var grouped: Set<String>

    /// - Parameter store: where the choice is kept; nil keeps it for this launch only.
    init(store: (any PreferenceStore)?) {
        self.store = store
        let text = store?.string(forKey: Self.key)
        grouped = Set(text.flatMap { try? JSONDecoder().decode([String].self, from: Data($0.utf8)) } ?? [])
    }

    func isGrouped(_ project: ProjectID?) -> Bool {
        project.map { grouped.contains($0.description) } ?? false
    }

    func setGrouped(_ project: ProjectID, _ isOn: Bool) {
        if isOn { grouped.insert(project.description) } else { grouped.remove(project.description) }
        guard let store, let data = try? JSONEncoder().encode(grouped.sorted()) else { return }
        store.setString(String(decoding: data, as: UTF8.self), forKey: Self.key)
    }
}
