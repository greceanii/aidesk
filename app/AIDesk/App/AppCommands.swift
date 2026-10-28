import AIDeskCore
import AppKit
import SwiftUI

/// The menus and the hotkeys of the agreed `UX.md` table (03.6).
///
/// Every app shortcut has Command: Ctrl, Option, Esc, Tab and Shift+Tab
/// with a terminal focused belong to the terminal. AppKit offers a key with
/// Command to the menu before the terminal (SwiftTerm hands such keys to the
/// menu unless the program asked for them), so these shortcuts work from a
/// focused terminal and never take terminal input.
///
/// Cmd+Shift+U shows the next session that needs the user (04). Cmd+P finds
/// a file of the shown workspace; Cmd+S saves only while the editor's text
/// has the focus, so it never acts from a terminal (06.9).
struct AppCommands: Commands {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        // The only way to open a SwiftUI window from AppKit code (`MainWindow`).
        let _ = model.keepOpenMainWindow(openWindow)
        CommandGroup(replacing: .newItem) {
            Button("New Session") {
                // The current tab's environment, or the one chosen in the tree (phase 15).
                model.newSession(
                    model.currentSession?.provider ?? .shell,
                    workspace: model.currentSession?.session.workspaceID ?? model.currentWorkspaceID)
            }
            .keyboardShortcut("t", modifiers: .command)
            .disabled(
                model.selectedProject == nil || !windowIsOpen
                    || model.isMissingWorktree(model.currentSession?.session.workspaceID))
            ForEach(SessionProvider.allCases, id: \.self) { provider in
                Button("New \(provider.displayName) Session") { model.newSession(provider) }
                    .disabled(model.selectedProject == nil || !windowIsOpen)
            }
            Button("New Session in Worktree…") {
                if let project = model.selectedProject { model.shell.worktreeSheet = project.id }
            }
            .disabled(model.selectedProject == nil || !windowIsOpen)
            Divider()
            AddProjectButton(model: model)
            Divider()
            Button("Find File…") { model.findFile() }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(model.selectedProject == nil || !windowIsOpen)
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save") { model.saveFocusedDocument() }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!model.shell.isEditorFocused || model.currentDocument?.isDirty != true)
            // Cmd+W hides the tab; the process keeps running (`UX.md`).
            Button("Close Tab") { closeTabOrWindow() }
                .keyboardShortcut("w", modifiers: .command)
            Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w", modifiers: [.command, .shift])
        }
        CommandMenu("Session") {
            // Every item acts on what the window shows; dialogs need it too.
            Group {
                Button("Show All Sessions") { toggleList(model.currentProjectID.map { .project($0) }) }
                    .keyboardShortcut("e", modifiers: .command)
                    .disabled(model.currentProjectID == nil)
                Button("Search Projects and Sessions") { toggleList(.everything) }
                    .keyboardShortcut("k", modifiers: .command)
                Divider()
                Button("Show Next Tab") { model.activateNeighbourTab(forward: true) }
                    .keyboardShortcut("]", modifiers: [.command, .shift])
                Button("Show Previous Tab") { model.activateNeighbourTab(forward: false) }
                    .keyboardShortcut("[", modifiers: [.command, .shift])
                Menu("Show Tab") {
                    ForEach(1..<10) { number in
                        Button(String("Tab \(number)")) { model.activateTab(number: number) }
                            .keyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: .command)
                    }
                }
                Divider()
                Button("Split") { model.openSplit() }
                    .keyboardShortcut("d", modifiers: .command)
                    .disabled(model.selectedProject == nil || model.isSplitOpen)
                Button("Close Split") { model.closeSplit() }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                    .disabled(!model.isSplitOpen)
                Button("Focus Terminal") { model.shell.terminalFocusRequest += 1 }
                    .keyboardShortcut("j", modifiers: .command)
                Button("Show Next Waiting Session") { model.showNextAttention() }
                    .keyboardShortcut("u", modifiers: [.command, .shift])
                    .disabled(model.attention.items.isEmpty)
                Divider()
                SessionActions(model: model, item: model.currentSession)
            }
            .disabled(!windowIsOpen)
        }
        CommandMenu("Project") {
            Group {
                Button("Previous Project") { model.selectNeighbourProject(forward: false) }
                    .keyboardShortcut(.upArrow, modifiers: [.command, .option])
                Button("Next Project") { model.selectNeighbourProject(forward: true) }
                    .keyboardShortcut(.downArrow, modifiers: [.command, .option])
            }
            .disabled(!windowIsOpen)
            Divider()
            AddProjectButton(model: model)
            if let project = model.selectedProject {
                ProjectActions(model: model, project: project)
                    .disabled(!windowIsOpen)
            }
        }
        CommandGroup(before: .toolbar) {
            Button(model.shell.isSidebarVisible ? "Hide Projects" : "Show Projects") {
                model.shell.isSidebarVisible.toggle()
            }
            Button(sidePanelShown ? "Hide Side Panel" : "Show Side Panel") {
                model.shell.toggleSidePanel(split: model.isSplitOpen)
            }
            .keyboardShortcut("b", modifiers: .command)
            Button(editorShown ? "Hide Editor" : "Show Editor") { model.toggleEditor() }
                .disabled(
                    model.documents.tabs(of: model.files?.workspace).isEmpty
                        && model.files.flatMap { model.documents.diffs[$0.workspace] } == nil)
            Button("Show Changes") { model.showChanges() }
                .disabled(model.selectedProject == nil || !windowIsOpen)
            Button("Branches…") { model.showBranches() }
                .keyboardShortcut("b", modifiers: [.command, .option])
                .disabled(model.branchRepositories.isEmpty || !windowIsOpen)
            Button("Show Timeline") { model.showTimelineTab() }
                .disabled(model.selectedProject == nil || !windowIsOpen)
            Divider()
            // A submenu with a check mark at the current choice (14.4).
            Picker("Appearance", selection: appearanceMode) {
                ForEach(AppearanceMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            // The terminal font size (phase 15); ⌘= also makes it bigger
            // (`AppDelegate`), as ⌘+ is typed with Shift on most layouts.
            Button("Bigger") { model.terminalFont.bigger() }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(!model.terminalFont.canGrow)
            Button("Smaller") { model.terminalFont.smaller() }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(!model.terminalFont.canShrink)
            Button("Actual Size") { model.terminalFont.actualSize() }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(model.terminalFont.isActualSize)
            Divider()
        }
        CommandMenu("Terminal") {
            // Option as Meta sends Option+B as ESC b (word back in both CLIs);
            // off, Option types the layout's characters (phase 02.6).
            Toggle("Use Option as Meta Key", isOn: $model.optionAsMeta)
            Divider()
            Button("Refresh Login Shell PATH") { model.refreshLoginShellPath() }
        }
        CommandGroup(replacing: .help) {
            // Phase 10 (10.9): versions and counters only, saved where the user chooses.
            Button("Export Diagnostics…") { DiagnosticsExport.export(model) }
            // Phase 11: the beta's activity log, kept by the user's own launches.
            Button("Show Activity Log") {
                if let folder = model.activityLog?.folder { NSWorkspace.shared.open(folder) }
            }
        }
    }

    private var sidePanelShown: Bool { model.shell.isSidePanelShown(split: model.isSplitOpen) }

    private var editorShown: Bool { model.documents.isEditorShown(for: model.files?.workspace) }

    private var windowIsOpen: Bool { model.shell.isWindowOpen }

    private var appearanceMode: Binding<AppearanceMode> {
        Binding(get: { model.appearance.mode }, set: { model.appearance.select($0) })
    }

    private func toggleList(_ scope: SessionListScope?) {
        model.shell.sessionList = model.shell.sessionList == scope ? nil : scope
        if scope == .everything { model.shell.isSidebarVisible = true }
    }

    /// With no tab to close, Cmd+W closes the window, as in other terminals;
    /// the app and its runs keep going (ADR-002). With the main window
    /// closed it closes the window in front, never a tab nobody sees.
    private func closeTabOrWindow() {
        if windowIsOpen, let item = model.currentSession {
            model.closeTab(item)
        } else {
            NSApp.keyWindow?.performClose(nil)
        }
    }
}

/// What can be done to one session: the Session menu, a tab's context menu
/// and the pane menu show the same items (`UX.md`, "Closing, archiving,
/// stopping"). Stop has no hotkey and always asks first.
struct SessionActions: View {
    let model: AppModel
    let item: SessionItem?

    var body: some View {
        NativeMenuContent(entries: Self.entries(model: model, item: item))
    }

    /// The rows, also of the tab's and the pane's Islands menus (phase 11).
    @MenuBuilder static func entries(model: AppModel, item: SessionItem?) -> [MenuEntry] {
        MenuEntry.button("Rename Session…", isEnabled: item != nil) { model.shell.renaming = item }
        MenuEntry.button("Close Tab", isEnabled: item?.hasTab == true) { if let item { model.closeTab(item) } }
        if let item, model.attentionItem(of: item) != nil {
            MenuEntry.button("Mark as Read") { model.markRead(item.id) }
        } else {
            MenuEntry.button("Mark as Unread", isEnabled: item != nil) { if let item { model.markUnread(item) } }
        }
        MenuEntry.divider
        MenuEntry.button(resumeTitle(item), isEnabled: item.map { model.canResume($0) } ?? false) {
            if let item { model.startNewRun(item, resuming: true) }
        }
        MenuEntry.button("Start New Run", isEnabled: item != nil && item?.isLive != true) {
            if let item { model.startNewRun(item, resuming: false) }
        }
        MenuEntry.divider
        MenuEntry.button("Archive Session", isEnabled: item != nil && item?.visibility != .archived) {
            guard let item else { return }
            if !model.archive(item) { model.shell.archivingLive = item }
        }
        MenuEntry.button("Stop Session…", isEnabled: item?.isLive == true) {
            if let item { model.shell.stopping = .init(item: item, forced: false) }
        }
        MenuEntry.button("Force Stop Session…", isEnabled: item?.isLive == true) {
            if let item { model.shell.stopping = .init(item: item, forced: true) }
        }
        MenuEntry.button("Delete Session…", isEnabled: item != nil && item?.isLive != true, isDestructive: true) {
            model.shell.deleting = item
        }
    }

    /// "Resume Claude Code Conversation": the agent's own resume, in a new run.
    private static func resumeTitle(_ item: SessionItem?) -> String {
        guard let item, item.provider != .shell else { return "Resume Conversation" }
        return "Resume \(item.provider.displayName) Conversation"
    }
}

/// What can be done to one project: the Project menu and the sidebar's
/// context menu. Removing a project never touches its directory.
struct ProjectActions: View {
    let model: AppModel
    let project: Project

    var body: some View {
        NativeMenuContent(entries: Self.entries(model: model, project: project))
    }

    @MenuBuilder static func entries(model: AppModel, project: Project) -> [MenuEntry] {
        MenuEntry.button("Rename Project…") { model.shell.renamingProject = project.id }
        MenuEntry.button(project.isFavorite ? "Unpin" : "Pin") {
            model.projects.setPinned(project.id, !project.isFavorite)
        }
        MenuEntry.submenu("Move to Group") {
            for group in model.projects.groups {
                MenuEntry.button(group, isEnabled: project.groupName != group) {
                    model.projects.setGroup(project.id, group)
                }
            }
            if !model.projects.groups.isEmpty { MenuEntry.divider }
            MenuEntry.button("New Group…") { model.shell.groupingProject = project.id }
            MenuEntry.button("No Group", isEnabled: project.groupName != nil) {
                model.projects.setGroup(project.id, nil)
            }
        }
        MenuEntry.button("Show in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting([
                URL(filePath: project.rootPath, directoryHint: .isDirectory)
            ])
        }
        MenuEntry.divider
        MenuEntry.button("Remove from List…") { model.shell.removingProject = project.id }
    }
}

/// "Add Project…" of the menus. It waits for the saved list: a project
/// added while the list is read would miss its duplicate check.
struct AddProjectButton: View {
    let model: AppModel

    var body: some View {
        Button("Add Project…") { ProjectPicker.addProject(to: model) }
            .disabled(!model.projects.isLoaded)
    }
}

/// The directory chooser for "Add Project…".
@MainActor
enum ProjectPicker {
    static func addProject(to model: AppModel) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Add Project"
        panel.message = "Choose the folder of a project. AIDesk starts its sessions there."
        if let current = model.selectedProject {
            panel.directoryURL = URL(filePath: current.rootPath, directoryHint: .isDirectory)
                .deletingLastPathComponent()
        }
        if panel.runModal() == .OK, let url = panel.url {
            model.addProject(directory: url.path(percentEncoded: false))
        }
    }
}
