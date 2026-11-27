import AIDeskCore
import Foundation
import Testing

/// Groups of projects made and arranged in the app (phase 22, F40).
struct ProjectGroupsTests {
    private func project(_ name: String, group: String? = nil, pinned: Bool = false, order: Int) -> Project {
        Project(
            id: ProjectID(UUID()), name: name, rootPath: "/p/\(name)", group: group, isFavorite: pinned,
            sortOrder: order,
            createdAt: Date(timeIntervalSince1970: 0))
    }

    @Test func theGroupsFollowTheSavedOrderThenTheOthersByName() {
        let projects = [
            project("quill", group: "Clients", order: 0), project("orbit", group: "Internal", order: 1),
            project("tide", group: "archive", order: 2), project("sandbox", order: 3),
            project("lumen", group: "Clients", pinned: true, order: 4),
        ]
        // Before the user arranges anything: by name, as before phase 22.
        #expect(
            ProjectSection.sections(of: projects).map(\.title) == [
                "Pinned", "archive", "Clients", "Internal", "Projects",
            ])
        // Internal first, and an empty group made in the app.
        let saved = ["Internal", "Design", "Clients"]
        #expect(
            ProjectGroupOrder.names(saved: saved, projects: projects) == ["Internal", "Design", "Clients", "archive"])
        let sections = ProjectSection.sections(of: projects, groupOrder: saved)
        #expect(sections.map(\.title) == ["Pinned", "Internal", "Design", "Clients", "archive", "Projects"])
        #expect(sections[2].projects.isEmpty)
        // The pinned project of Clients is listed among the pinned only.
        #expect(sections[3].projects.map(\.name) == ["quill"])
        #expect(
            ProjectSection.sidebarOrder(of: projects, groupOrder: saved).count == projects.count)
    }

    /// While a project is dragged, an empty Pinned and Projects are places
    /// to drop it: the first pin, a project taken out of the last group.
    @Test func aDragListsAnEmptyPinnedAndProjects() {
        let projects = [project("quill", group: "Clients", order: 0), project("orbit", group: "Clients", order: 1)]
        #expect(ProjectSection.sections(of: projects).map(\.title) == ["Clients"])
        let dragging = ProjectSection.sections(of: projects, keepsEmpty: true)
        #expect(dragging.map(\.title) == ["Pinned", "Clients", "Projects"])
        #expect(dragging[0].projects.isEmpty && dragging[2].projects.isEmpty)
        // The order of the projects for ⌃⌘↑ / ↓ is the same either way.
        #expect(dragging.flatMap(\.projects) == ProjectSection.sections(of: projects).flatMap(\.projects))
    }

    @Test func aSavedNameIsListedOnce() {
        #expect(ProjectGroupOrder.names(saved: ["A", "B", "A"], projects: []) == ["A", "B"])
        #expect(ProjectGroupOrder.clean("  Design ") == "Design")
        #expect(ProjectGroupOrder.clean("   ") == nil)
    }

    @Test func groupsMoveAndStep() {
        let names = ["Clients", "Internal", "Design"]
        #expect(ProjectGroupOrder.moved("Clients", before: nil, in: names) == ["Internal", "Design", "Clients"])
        #expect(ProjectGroupOrder.moved("Design", before: "Clients", in: names) == ["Design", "Clients", "Internal"])
        #expect(ProjectGroupOrder.moved("Other", before: "Clients", in: names) == names)
        #expect(ProjectGroupOrder.stepped("Clients", up: true, in: names) == names)
        #expect(ProjectGroupOrder.stepped("Clients", up: false, in: names) == ["Internal", "Clients", "Design"])
        #expect(ProjectGroupOrder.stepped("Design", up: false, in: names) == names)
    }

    @Test func aDraggedProjectLandsInTheSectionUnderThePointer() {
        let (a, b, c, d) = (ProjectID(UUID()), ProjectID(UUID()), ProjectID(UUID()), ProjectID(UUID()))
        let spans: [ProjectID: ClosedRange<Double>] = [a: 20...40, b: 70...90, c: 90...110, d: 140...160]
        let sections = [
            SidebarDrop.Section(kind: .pinned, header: 0...20, rows: [a]),
            SidebarDrop.Section(kind: .group("Clients"), header: 50...70, rows: [b, c]),
            SidebarDrop.Section(kind: .group("Design"), header: 115...125, rows: []),
            SidebarDrop.Section(kind: .ungrouped, header: 125...140, rows: [d]),
        ]
        func slot(_ y: Double) -> SidebarDrop.ProjectSlot? {
            SidebarDrop.projectSlot(at: y, sections: sections, spans: spans, moving: d)
        }
        #expect(slot(-5) == .init(section: .pinned, before: a))
        #expect(slot(35) == .init(section: .pinned, before: nil))
        #expect(slot(60) == .init(section: .group("Clients"), before: b))
        #expect(slot(95) == .init(section: .group("Clients"), before: c))
        #expect(slot(108) == .init(section: .group("Clients"), before: nil))
        // An empty group: its header takes the drop.
        #expect(slot(118) == .init(section: .group("Design"), before: nil))
        #expect(slot(150) == .init(section: .ungrouped, before: nil))
        #expect(SidebarDrop.projectSlot(at: 0, sections: [], spans: spans, moving: d) == nil)
    }

    @Test func aDraggedGroupLandsBetweenGroups() {
        let spans: [String: ClosedRange<Double>] = ["Clients": 50...110, "Internal": 110...170, "Design": 170...190]
        let groups = ["Clients", "Internal", "Design"]
        #expect(SidebarDrop.groupSlot(at: 60, groups: groups, spans: spans, moving: "Design") == "Clients")
        #expect(SidebarDrop.groupSlot(at: 150, groups: groups, spans: spans, moving: "Clients") == "Design")
        #expect(SidebarDrop.groupSlot(at: 185, groups: groups, spans: spans, moving: "Clients") == nil)
    }
}

/// "In Work", the day's projects (phase 22, F43).
struct InWorkTests {
    @Test func theListKeepsItsOrderAndOnlyProjectsThatExist() throws {
        let projects = ["lumen", "harbor", "orbit"].enumerated().map { index, name in
            Project(
                id: ProjectID(UUID()), name: name, rootPath: "/p/\(name)", isFavorite: name == "lumen",
                sortOrder: index, createdAt: Date(timeIntervalSince1970: 0))
        }
        let gone = ProjectID(UUID())
        let order = [projects[2].id, gone, projects[0].id, projects[2].id]
        let section = ProjectSection.inWork(of: projects, order: order)
        #expect(section.kind == .inWork && section.title == "In Work")
        // A pinned project is listed too; a removed one and a repeat are not.
        #expect(section.projects.map(\.name) == ["orbit", "lumen"])
        // Move Up / Down within the list.
        #expect(ProjectSection.step(of: projects[0].id, up: true, in: [section]) == ReorderStep(before: projects[2].id))
        #expect(ProjectSection.step(of: projects[0].id, up: false, in: [section]) == nil)
    }

    @Test func aSettingWithoutTheTabDecodes() throws {
        let saved = try JSONDecoder().decode(SavedInWork.self, from: Data(#"{"projects":[]}"#.utf8))
        #expect(saved == SavedInWork())
        let empty = try JSONDecoder().decode(SavedInWork.self, from: Data("{}".utf8))
        #expect(!empty.isShown && empty.projects.isEmpty)
    }
}
