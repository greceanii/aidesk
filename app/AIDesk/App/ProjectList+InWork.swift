import AIDeskCore
import Foundation

/// "In Work", the day's projects (phase 22, F43): a flat list in its own
/// order beside Projects, a project added and removed by its star or its
/// menu. It stays until the user removes a project from it.
extension ProjectList {
    /// The saved list and tab, at the launch.
    func restoreInWork(_ saved: SavedInWork) {
        setInWork(saved.projects, shows: saved.isShown, saving: false)
    }

    func isInWork(_ id: ProjectID) -> Bool { inWork.contains(id) }

    /// Adds a project at the list's end, or takes it out.
    func setInWork(_ id: ProjectID, _ isIn: Bool) {
        guard isIn != isInWork(id), !isIn || project(id) != nil else { return }
        setInWorkList(isIn ? inWork + [id] : inWork.filter { $0 != id })
    }

    /// Projects or In Work; kept across a restart.
    func showInWork(_ shows: Bool) {
        setInWork(inWork, shows: shows, saving: true)
    }

    /// The In Work tab's list, the projects that still exist.
    var inWorkSection: ProjectSection { ProjectSection.inWork(of: projects, order: inWork) }

    /// What the projects island lists in the tab shown.
    var shownSections: [ProjectSection] { showsInWork ? [inWorkSection] : sections }

    /// `shownSections` while a project is dragged: an empty Pinned and
    /// Projects are listed too, as places to drop it (F40).
    var dropSections: [ProjectSection] {
        showsInWork ? [inWorkSection] : ProjectSection.sections(of: projects, groupOrder: groupOrder, keepsEmpty: true)
    }

    /// Previous / Next Project walk the list shown; an empty In Work, Projects.
    var shownOrder: [ProjectID] {
        let listed = inWorkSection.projects.map(\.id)
        return showsInWork && !listed.isEmpty ? listed : sidebarOrder
    }

    func setInWorkList(_ ids: [ProjectID]) {
        setInWork(ids, shows: showsInWork, saving: true)
    }
}
