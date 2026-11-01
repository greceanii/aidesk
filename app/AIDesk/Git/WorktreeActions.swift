import AIDeskCore
import Foundation
import Observation
import SwiftUI

/// What the projects island hides (phase 15, the user's decision at gate 3,
/// 2026-10-22): projects moved to its "Hidden" group, and worktrees left out
/// of a project's tree. A per-user preference; nothing in Git or on disk
/// changes, and hidden projects keep their sessions running.
@MainActor
@Observable
final class SidebarVisibility {
    static let projectsKey = "hiddenProjects"
    static let worktreesKey = "hiddenWorktrees"

    /// Hidden with no time, until the user shows them.
    private(set) var alwaysHiddenProjects: Set<ProjectID>
    /// Hidden until a moment (phase 16, F10): kept in the store, not here,
    /// and restored at launch (`AppModel+HideUntil`).
    private(set) var hiddenUntil: [ProjectID: Date] = [:]
    /// Every project in the Hidden group.
    var hiddenProjects: Set<ProjectID> { alwaysHiddenProjects.union(hiddenUntil.keys) }
    /// Worktree folders hidden from each project's tree.
    private(set) var hiddenWorktrees: [ProjectID: Set<String>]
    /// Projects whose hidden worktrees are shown for now (not kept).
    var showsHiddenWorktrees: Set<ProjectID> = []
    @ObservationIgnored private let store: (any PreferenceStore)?

    init(store: (any PreferenceStore)?) {
        self.store = store
        let projects = Self.decode([String].self, store?.string(forKey: Self.projectsKey)) ?? []
        alwaysHiddenProjects = Set(projects.compactMap(ProjectID.init))
        let worktrees = Self.decode([String: [String]].self, store?.string(forKey: Self.worktreesKey)) ?? [:]
        hiddenWorktrees = Dictionary(
            uniqueKeysWithValues: worktrees.compactMap { key, paths in ProjectID(key).map { ($0, Set(paths)) } })
    }

    func isHidden(_ project: ProjectID) -> Bool {
        alwaysHiddenProjects.contains(project) || hiddenUntil[project] != nil
    }

    /// With no time, or shown again; a moment set before no longer counts.
    func setHidden(_ project: ProjectID, _ hidden: Bool) {
        hiddenUntil[project] = nil
        if hidden { alwaysHiddenProjects.insert(project) } else { alwaysHiddenProjects.remove(project) }
        save()
    }

    func hide(_ project: ProjectID, until moment: Date) {
        hiddenUntil[project] = moment
        alwaysHiddenProjects.remove(project)
        save()
    }

    func restore(hiddenUntil saved: [SavedHiddenUntil]) {
        hiddenUntil = Dictionary(saved.map { ($0.project, $0.until) }, uniquingKeysWith: { _, last in last })
    }

    func isHidden(worktree path: String, in project: ProjectID) -> Bool {
        hiddenWorktrees[project]?.contains(path) ?? false
    }

    func setHidden(worktree path: String, in project: ProjectID, _ hidden: Bool) {
        if hidden {
            hiddenWorktrees[project, default: []].insert(path)
        } else {
            hiddenWorktrees[project]?.remove(path)
            if hiddenWorktrees[project]?.isEmpty == true { hiddenWorktrees[project] = nil }
        }
        save()
    }

    /// A worktree removed, or a project gone, is forgotten: a worktree
    /// made at the same folder later is not hidden.
    func forget(worktree path: String) {
        guard hiddenWorktrees.values.contains(where: { $0.contains(path) }) else { return }
        for project in hiddenWorktrees.keys { hiddenWorktrees[project]?.remove(path) }
        hiddenWorktrees = hiddenWorktrees.filter { !$0.value.isEmpty }
        save()
    }

    func forget(_ project: ProjectID) {
        guard isHidden(project) || hiddenWorktrees[project] != nil else { return }
        alwaysHiddenProjects.remove(project)
        hiddenUntil[project] = nil
        hiddenWorktrees[project] = nil
        showsHiddenWorktrees.remove(project)
        save()
    }

    private func save() {
        guard let store else { return }
        let projects = alwaysHiddenProjects.map(\.description).sorted()
        let worktrees = Dictionary(
            uniqueKeysWithValues: hiddenWorktrees.map { ($0.key.description, $0.value.sorted()) })
        if let text = Self.encode(projects) { store.setString(text, forKey: Self.projectsKey) }
        if let text = Self.encode(worktrees) { store.setString(text, forKey: Self.worktreesKey) }
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ text: String?) -> T? {
        text.flatMap { try? JSONDecoder().decode(type, from: Data($0.utf8)) }
    }

    private static func encode(_ value: some Encodable) -> String? {
        (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) }
    }
}

/// A row of a project's worktree tree that a menu acts on.
struct WorktreeTarget: Equatable {
    let project: ProjectID
    let entry: WorktreeEntry
}

extension AppModel {
    /// Why the worktree cannot be removed now: its running sessions or
    /// unsaved files; nil when nothing stands in the way.
    ///
    /// The folder is looked at in every project, not only the row's: a
    /// project can be added at a worktree another project lists, or attach
    /// it too, and its sessions and files are in that folder all the same.
    func removalBlocker(of target: WorktreeTarget) -> String? {
        if target.entry.isMain { return "The main folder of the repository is not a worktree to remove." }
        if target.entry.isProjectFolder { return "This is the project's own folder, not a worktree to remove." }
        let folder = GitPaths.canonical(target.entry.id)
        let inFolder = workspaces.values.filter { GitPaths.contains(folder, GitPaths.canonical($0.workingDirectory)) }
        if let other = projects.projects.first(where: { GitPaths.contains(folder, GitPaths.canonical($0.rootPath)) }) {
            return "It is the folder of the project “\(other.name)”; remove that project from AIDesk first."
        }
        let live = sessions.filter { $0.isLive && GitPaths.contains(folder, GitPaths.canonical($0.workingDirectory)) }
            .count
        if live > 0 { return "Stop its \(live == 1 ? "running session" : "\(live) running sessions") first." }
        let workspaceIDs = Set(inFolder.map(\.id))
        let unsaved = documents.dirtyDocuments.filter {
            workspaceIDs.contains($0.key.workspace) || GitPaths.contains(folder, $0.key.canonicalPath)
        }.count
        if unsaved > 0 {
            return "Save or close its \(unsaved == 1 ? "unsaved file" : "\(unsaved) unsaved files") first."
        }
        return nil
    }

    /// Whether `folder` is in a worktree being removed: no session starts
    /// there until Git is done, so none runs in a folder Git deletes.
    func isBeingRemoved(_ folder: String) -> Bool {
        guard !worktreeLists.removing.isEmpty else { return false }
        let folder = GitPaths.canonical(folder)
        return worktreeLists.removing.contains { GitPaths.contains($0, folder) }
    }

    /// Removes a worktree with `git worktree remove` (no `--force`): Git
    /// refuses one with changes and says why. Its sessions are archived and
    /// keep their history; the branch stays. Returns the problem, if any.
    func removeWorktree(_ target: WorktreeTarget) async -> String? {
        if let blocker = removalBlocker(of: target) { return blocker }
        // The row says "removing…" from the click until Git is done, and
        // no session starts in the folder meanwhile (`isBeingRemoved`).
        worktreeLists.removing.insert(target.entry.id)
        defer { worktreeLists.removing.remove(target.entry.id) }
        guard let git, let project = projects.project(target.project) else { return GitProblem.gitNotFound.description }
        let location: GitLocation
        switch await repository(of: project, nested: target.entry.repository) {
        case .failure(let error): return error.text
        case .success(let found): location = found
        }
        do throws(GitProblem) {
            try await git.removeWorktree(at: target.entry.id, in: location)
        } catch {
            return error.description
        }
        // Every project that attached the worktree loses it, not only the row's.
        let folder = GitPaths.canonical(target.entry.id)
        for workspace in workspaces.values
        where workspace.kind == .worktree && GitPaths.same(GitPaths.canonical(workspace.workingDirectory), folder) {
            for item in sessions(of: workspace.projectID) where item.session.workspaceID == workspace.id {
                archive(item)
            }
            if chosenWorkspaceByProject[workspace.projectID] == workspace.id {
                chosenWorkspaceByProject[workspace.projectID] = nil
            }
            var record = workspace
            record.availability = .unavailable
            workspaces[workspace.id] = record
            persistence.save(record)
        }
        // A worktree made again at the same folder is not hidden.
        sidebarVisibility.forget(worktree: target.entry.id)
        navigationChanged()
        worktreeLists.reload(project, git: git)
        if target.entry.repository != nil { projectRepositories.reload(git: git) }
        return nil
    }

    /// How many of the project's worktrees are hidden from its tree.
    func hiddenWorktreeCount(of project: ProjectID) -> Int {
        let hidden = sidebarVisibility.hiddenWorktrees[project] ?? []
        guard !hidden.isEmpty else { return 0 }
        guard let list = worktreeLists.lists[project] else { return hidden.count }
        return list.filter { hidden.contains($0.path) }.count
    }

    /// A new branch from the row's branch, switched to in its folder or not.
    func createBranch(_ name: String, from target: WorktreeTarget, switching: Bool) async -> String? {
        guard let git else { return GitProblem.gitNotFound.description }
        guard let base = target.entry.branch else { return "The folder has no branch checked out to start from." }
        let location: GitLocation?
        do throws(GitProblem) {
            location = try await git.location(of: target.entry.id)
        } catch {
            return error.description
        }
        guard let location else { return "The folder is not in a Git repository." }
        // The row may lag behind a switch made in a terminal: the folder's
        // HEAD now is the base the dialog promised, or nothing is created.
        if let current = location.readHead(), current.branchName != base {
            if let project = projects.project(target.project) { worktreeLists.reload(project, git: git) }
            let now = current.branchName.map { "“\($0)”" } ?? "a detached HEAD"
            return "“\(base)” is no longer checked out in this folder; it has \(now) now. Nothing was created."
        }
        do throws(WorktreeCreationError) {
            try await git.createBranch(name, from: base, switching: switching, at: location)
        } catch {
            return error.description
        }
        if let project = projects.project(target.project) { worktreeLists.reload(project, git: git) }
        workspaceGit?.probe()
        return nil
    }

    /// Starts a session in the row's folder, attaching a worktree made
    /// outside AIDesk first (AIDesk's record only).
    func newSession(_ provider: SessionProvider, in target: WorktreeTarget) {
        if let workspace = target.entry.workspace {
            newSession(provider, in: target.project, workspace: workspace)
            return
        }
        guard let project = projects.project(target.project) else { return }
        Task {
            if case .success(let workspace) = await attachWorktree(
                at: target.entry.id, to: project, repository: target.entry.repository)
            {
                newSession(provider, in: target.project, workspace: workspace.id)
            }
        }
    }
}

/// The menu of a main folder or worktree row (phase 15, gate 3).
@MainActor
enum WorktreeActions {
    @MenuBuilder static func entries(model: AppModel, target: WorktreeTarget) -> [MenuEntry] {
        let entry = target.entry
        MenuEntry.submenu("New Session Here", isEnabled: !entry.isMissing) {
            for provider in SessionProvider.allCases {
                MenuEntry.button(provider.displayName) { model.newSession(provider, in: target) }
            }
        }
        MenuEntry.divider
        MenuEntry.button(
            entry.branch.map { "New Branch from “\($0)”…" } ?? "New Branch…",
            isEnabled: !entry.isMissing && entry.branch != nil
        ) { model.shell.branchingFrom = target }
        // The worktree sheet makes worktrees of the project's own repository.
        if entry.repository == nil {
            MenuEntry.button(
                entry.branch.map { "New Worktree from “\($0)”…" } ?? "New Worktree…", isEnabled: entry.branch != nil
            ) {
                model.shell.worktreeSheetBase = entry.branch
                model.shell.worktreeSheet = target.project
            }
        }
        MenuEntry.divider
        MenuEntry.button("Show in Finder", isEnabled: !entry.isMissing) { FileActions.reveal(entry.id) }
        MenuEntry.button("Copy Path") { FileActions.copy(entry.id) }
        MenuEntry.button("Copy Branch Name", isEnabled: entry.branch != nil) { entry.branch.map(FileActions.copy) }
        // Any row but the project's own folder can leave the tree (a main
        // folder elsewhere too, the user, 2026-10-28); a worktree can be removed.
        if !entry.isProjectFolder {
            MenuEntry.divider
            let hidden = model.sidebarVisibility.isHidden(worktree: entry.id, in: target.project)
            MenuEntry.button(hidden ? "Unhide" : "Hide") {
                model.sidebarVisibility.setHidden(worktree: entry.id, in: target.project, !hidden)
            }
        }
        if entry.isWorktree {
            MenuEntry.button("Remove Worktree…", isDestructive: true) { model.shell.removingWorktree = target }
        }
    }
}

extension View {
    /// The dialogs of the worktree menu: removing one and a new branch.
    func worktreeDialogs(model: AppModel) -> some View {
        modifier(WorktreeDialogs(model: model))
    }
}

struct WorktreeDialogs: ViewModifier {
    @Bindable var model: AppModel
    @State private var branchName = ""

    func body(content: Content) -> some View {
        content
            .alert(
                removeTitle, isPresented: isPresent(\.removingWorktree), presenting: model.shell.removingWorktree
            ) { target in
                if model.removalBlocker(of: target) != nil {
                    Button("OK", role: .cancel) {}
                } else {
                    Button("Remove", role: .destructive) {
                        Task {
                            if let problem = await model.removeWorktree(target) {
                                model.shell.worktreeActionProblem = problem
                            }
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                }
            } message: { target in
                Text(model.removalBlocker(of: target) ?? removeMessage(target))
            }
            .alert(branchTitle, isPresented: isPresent(\.branchingFrom), presenting: model.shell.branchingFrom) {
                target in
                TextField("Branch name", text: $branchName)
                Button("Create and Switch") { create(target, switching: true) }
                    .keyboardShortcut(.defaultAction)
                Button("Create") { create(target, switching: false) }
                Button("Cancel", role: .cancel) {}
            } message: { target in
                Text(
                    "Starts at the last commit of “\(target.entry.branch ?? "")”. Create and Switch checks it out in "
                        + "\((target.entry.id as NSString).abbreviatingWithTildeInPath); your uncommitted changes "
                        + "stay in the folder.")
            }
            .onChange(of: model.shell.branchingFrom) { branchName = "" }
            .alert(
                "The worktree action failed",
                isPresented: Binding(
                    get: { model.shell.worktreeActionProblem != nil },
                    set: { if !$0 { model.shell.worktreeActionProblem = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.shell.worktreeActionProblem ?? "")
            }
    }

    private var removeTitle: String {
        let name = model.shell.removingWorktree?.entry.name ?? ""
        if let target = model.shell.removingWorktree, model.removalBlocker(of: target) != nil {
            return "“\(name)” cannot be removed now"
        }
        return "Remove the worktree “\(name)”?"
    }

    private func removeMessage(_ target: WorktreeTarget) -> String {
        let folder = (target.entry.id as NSString).abbreviatingWithTildeInPath
        let sessions =
            target.entry.workspace.map { workspace in
                model.sessions(of: target.project).filter { $0.session.workspaceID == workspace }.count
            } ?? 0
        let archived =
            sessions == 0
            ? "" : " Its \(sessions == 1 ? "session is" : "\(sessions) sessions are") archived and keep their history."
        return "git worktree remove deletes \(folder). Git refuses it while the folder has changes that are not "
            + "committed; the branch “\(target.entry.branch ?? target.entry.name)” stays.\(archived)"
    }

    private var branchTitle: String {
        "New Branch from “\(model.shell.branchingFrom?.entry.branch ?? "")”"
    }

    private func create(_ target: WorktreeTarget, switching: Bool) {
        let name = branchName.trimmingCharacters(in: .whitespaces)
        Task {
            if let problem = await model.createBranch(name, from: target, switching: switching) {
                model.shell.worktreeActionProblem = problem
            }
        }
    }

    private func isPresent(_ path: ReferenceWritableKeyPath<ShellState, WorktreeTarget?>) -> Binding<Bool> {
        Binding(
            get: { model.shell[keyPath: path] != nil },
            set: { if !$0 { model.shell[keyPath: path] = nil } })
    }
}
