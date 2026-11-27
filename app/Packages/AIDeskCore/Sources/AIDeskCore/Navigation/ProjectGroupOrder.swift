import Foundation

/// The order of the groups of projects (phase 22, F40): made, renamed,
/// deleted and arranged in the app, kept in AIDesk's store as a list of
/// names. A project's group stays its own `group`; a group only projects
/// name (from `projects.json` or an older AIDesk) is listed after the saved
/// ones, by name, until the user arranges it — never twice.
public enum ProjectGroupOrder {
    /// The sidebar's groups in order: the saved names, then the names only
    /// projects carry, sorted as before phase 22 (names that differ only in
    /// case are different groups and sort next to each other).
    public static func names(saved: [String], projects: [Project]) -> [String] {
        var seen: Set<String> = []
        let kept = saved.filter { seen.insert($0).inserted }
        let others = Set(projects.compactMap(\.groupName)).subtracting(seen).sorted {
            let order = $0.localizedStandardCompare($1)
            return order == .orderedSame ? $0 < $1 : order == .orderedAscending
        }
        return kept + others
    }

    /// A group's name as typed: without surrounding blanks; nil when blank.
    public static func clean(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// `name` placed before `target`; nil places it last.
    public static func moved(_ name: String, before target: String?, in names: [String]) -> [String] {
        guard names.contains(name), name != target else { return names }
        var result = names.filter { $0 != name }
        let index = target.flatMap { result.firstIndex(of: $0) } ?? result.endIndex
        result.insert(name, at: index)
        return result
    }

    /// `name` one place up (`up`) or down; unchanged at an end.
    public static func stepped(_ name: String, up: Bool, in names: [String]) -> [String] {
        guard let index = names.firstIndex(of: name) else { return names }
        let other = up ? index - 1 : index + 1
        guard names.indices.contains(other) else { return names }
        var result = names
        result.swapAt(index, other)
        return result
    }
}
