import AIDeskCore
import Foundation

/// Groups of projects made, renamed, arranged and deleted in the app
/// (phase 22, F40). The list and its saving are `ProjectList`'s; here is
/// what the sidebar's name field and Delete Group… need.
extension AppModel {
    /// Opens the name field of a new group; once named, `project` goes into it.
    func newProjectGroup(moving project: ProjectID? = nil) {
        shell.isSidebarVisible = true
        // The field is in the Projects tab (F43).
        projects.showInWork(false)
        shell.namingProjectGroup = ShellState.ProjectGroupNaming(renaming: nil, moving: project)
    }

    /// Opens the name field over the group's header.
    func renameProjectGroup(_ name: String) {
        shell.namingProjectGroup = ShellState.ProjectGroupNaming(renaming: name, moving: nil)
    }

    /// Return in the name field: a blank name changes nothing.
    func finishNamingProjectGroup(_ text: String) {
        guard let naming = shell.namingProjectGroup else { return }
        shell.namingProjectGroup = nil
        if let old = naming.renaming {
            projects.renameGroup(old, to: text)
            return
        }
        guard let name = projects.createGroup(text) else { return }
        if let project = naming.moving { projects.setGroup(project, name) }
    }

    /// Esc in the name field.
    func cancelNamingProjectGroup() {
        shell.namingProjectGroup = nil
    }

    /// Delete Group…: an empty group goes at once; else the user is asked.
    func requestDeletingProjectGroup(_ name: String) {
        if projects.projectCount(ofGroup: name) == 0 {
            projects.deleteGroup(name)
        } else {
            shell.deletingProjectGroup = name
        }
    }
}
