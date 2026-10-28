import AIDeskCore
import Foundation
import Observation

/// Each project's colour (phase 11, P4.A): one of the eight mark colours on
/// its folder symbol in the projects island, and the first of its
/// repositories' squares. A project takes one by itself, from its id, so it
/// keeps it however the list is ordered; the project's menu chooses
/// another. The choices are kept for the user (not project data, so the
/// database is not changed).
@MainActor
@Observable
final class ProjectColors {
    static let key = "projectColors"
    @ObservationIgnored private let store: (any PreferenceStore)?
    private var chosen: [String: Int]

    /// - Parameter store: where the choices are kept; nil keeps them for this launch only.
    init(store: (any PreferenceStore)?) {
        self.store = store
        let text = store?.string(forKey: Self.key)
        chosen = text.flatMap { try? JSONDecoder().decode([String: Int].self, from: Data($0.utf8)) } ?? [:]
    }

    /// The project's mark colour, 0…7.
    func index(of project: ProjectID) -> Int {
        chosen[project.description] ?? Self.automatic(for: project)
    }

    /// Whether the user chose the colour (else it is the automatic one).
    func isChosen(_ project: ProjectID) -> Bool { chosen[project.description] != nil }

    /// A colour of the user's, or nil for the automatic one.
    func setIndex(_ index: Int?, for project: ProjectID) {
        chosen[project.description] = index.map { (($0 % 8) + 8) % 8 }
        guard let store, let data = try? JSONEncoder().encode(chosen) else { return }
        store.setString(String(decoding: data, as: UTF8.self), forKey: Self.key)
    }

    /// The same for a project in every launch: the sum of its id's bytes
    /// (`Hasher` is seeded anew each launch).
    nonisolated static func automatic(for project: ProjectID) -> Int {
        project.description.utf8.reduce(0) { ($0 + Int($1)) % 8 }
    }

    /// The colours' names for the project's menu, in the order of `mark1`…`mark8`.
    static let names = ["Red", "Orange", "Yellow", "Green", "Teal", "Blue", "Purple", "Pink"]
}
