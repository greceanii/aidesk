import AIDeskCore
import AIDeskStore
import Foundation
import Testing

@testable import AIDesk

/// Groups of projects made, renamed, arranged and deleted in the app
/// (phase 22, F40), across a restart, and with groups that came only from
/// the projects (`projects.json`, an older AIDesk).
@MainActor
@Suite(.serialized)
final class ProjectGroupAppTests {
    private let root: URL

    init() throws {
        root = try FixturePaths.makeTemporaryDirectory(named: "project-groups")
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func launch() throws -> AppModel {
        AppModel(store: try SQLiteSessionStore(url: root.appending(path: "metadata.sqlite")))
    }

    private func titles(_ model: AppModel) -> [String] {
        model.projects.sections.map { section in
            "\(section.title): " + section.projects.map(\.name).joined(separator: ", ")
        }
    }

    @Test func groupsAreMadeArrangedAndKeptAcrossARestart() async throws {
        let first = try launch()
        await first.loadProjects()
        let ids = ["lumen", "quill", "atlas", "orbit", "sandbox"].map {
            first.addProject(directory: root.appending(path: $0).path).id
        }
        let (lumen, quill, atlas, orbit, sandbox) = (ids[0], ids[1], ids[2], ids[3], ids[4])
        first.projects.setPinned(lumen, true)
        // A group only a project names, as from projects.json.
        first.projects.setGroup(orbit, "Internal")
        #expect(first.projects.groups == ["Internal"])

        // New Group… from a project's menu: the field, then Return.
        first.newProjectGroup(moving: quill)
        #expect(first.shell.namingProjectGroup == .init(renaming: nil, moving: quill))
        first.finishNamingProjectGroup("  Clients ")
        #expect(first.shell.namingProjectGroup == nil)
        #expect(first.projects.groups == ["Clients", "Internal"])
        first.projects.setGroup(atlas, "Clients")
        // An empty group made in the app is listed; Esc and a blank name change nothing.
        first.newProjectGroup()
        first.finishNamingProjectGroup("Design")
        first.newProjectGroup()
        first.cancelNamingProjectGroup()
        first.newProjectGroup()
        first.finishNamingProjectGroup("   ")
        #expect(
            titles(first) == [
                "Pinned: lumen", "Design: ", "Clients: quill, atlas", "Internal: orbit", "Projects: sandbox",
            ])

        // Moving groups by the menu and by a drag.
        first.projects.stepGroup("Design", up: false)
        #expect(first.projects.groups == ["Clients", "Design", "Internal"])
        first.projects.moveGroup("Internal", before: "Clients")
        #expect(first.projects.groups == ["Internal", "Clients", "Design"])

        // A project dragged between sections: into a group, into Pinned, out of Pinned.
        first.projects.move(sandbox, to: .group("Clients"), before: atlas)
        first.projects.move(orbit, to: .pinned, before: lumen)
        first.projects.move(lumen, to: .ungrouped, before: nil)
        #expect(
            titles(first) == [
                "Pinned: orbit", "Internal: ", "Clients: quill, sandbox, atlas", "Design: ", "Projects: lumen",
            ])

        // Rename, and a rename onto another group's name merges them.
        first.renameProjectGroup("Design")
        first.finishNamingProjectGroup("Studio")
        first.projects.setGroup(atlas, "Studio")
        #expect(first.projects.groups == ["Internal", "Clients", "Studio"])
        await first.projects.flush()
        await first.persistence.flush()

        let second = try launch()
        await second.loadProjects()
        #expect(second.projects.groups == ["Internal", "Clients", "Studio"])
        #expect(
            titles(second) == [
                "Pinned: orbit", "Internal: ", "Clients: quill, sandbox", "Studio: atlas", "Projects: lumen",
            ])
        second.projects.renameGroup("Studio", to: "Clients")
        #expect(second.projects.groups == ["Internal", "Clients"])
        #expect(titles(second)[2] == "Clients: quill, sandbox, atlas")

        // Delete Group…: an empty group at once — Internal lists nothing, its
        // project is pinned — one with projects after asking.
        second.requestDeletingProjectGroup("Internal")
        #expect(second.shell.deletingProjectGroup == nil)
        #expect(second.projects.groups == ["Clients"])
        second.requestDeletingProjectGroup("Clients")
        #expect(second.shell.deletingProjectGroup == "Clients")
        second.projects.deleteGroup("Clients")
        #expect(second.projects.groups.isEmpty)
        #expect(titles(second) == ["Pinned: orbit", "Projects: quill, sandbox, lumen, atlas"])
        #expect(second.projects.project(orbit)?.group == nil)
        #expect(second.projects.projects.count == 5)
        #expect(
            SessionDialogs.deleteProjectGroupMessage(count: 3)
                == "Its 3 projects move to Projects. No project, session or file is closed or deleted.")
    }

    @Test func theSidebarListsTheNameFieldAndEmptyGroups() throws {
        let model = AppModel()
        let lumen = model.addProject(directory: "/private/tmp/aidesk-groups/lumen")
        let quill = model.addProject(directory: "/private/tmp/aidesk-groups/quill").id
        model.projects.setPinned(lumen.id, true)
        model.projects.setGroup(quill, "Clients")
        model.projects.createGroup("Design")
        func lines(_ naming: ShellState.ProjectGroupNaming?) -> [String] {
            SidebarLine.lines(
                sections: model.projects.sections, hidden: [], showsHidden: false, isExpanded: { _ in true },
                naming: naming
            ).map(\.id)
        }
        let pinned = "section|\(ProjectSection.Kind.pinned)"
        let design = "section|\(ProjectSection.Kind.group("Design"))"
        let clients = "section|\(ProjectSection.Kind.group("Clients"))"
        #expect(lines(nil) == [pinned, "project|\(lumen.id)", design, clients, "project|\(quill)"])
        // A new group's field first among the groups; a renamed group's in its header's place.
        #expect(
            lines(.init(renaming: nil, moving: nil)) == [
                pinned, "project|\(lumen.id)", "group-name-field", design, clients, "project|\(quill)",
            ])
        #expect(
            lines(.init(renaming: "Clients", moving: nil)) == [
                pinned, "project|\(lumen.id)", design, "group-name-field", "project|\(quill)",
            ])
    }
}
