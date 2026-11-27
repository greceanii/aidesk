import AIDeskCore
import SwiftUI

extension View {
    /// Rename, stop, archive and delete confirmations for sessions (03.8).
    func sessionDialogs(model: AppModel) -> some View {
        modifier(SessionDialogs(model: model))
    }

    /// Rename, new group and remove for projects (03.1).
    func projectDialogs(model: AppModel) -> some View {
        modifier(ProjectDialogs(model: model))
    }
}

/// The session dialogs of the agreed policy (`UX.md`, "Closing, archiving,
/// stopping"): a stop always asks while something runs; closing a live
/// session asks before it is stopped and moved to History; deleting asks
/// and never touches files.
struct SessionDialogs: ViewModifier {
    @Bindable var model: AppModel
    @State private var draft = ""
    /// The recordings of the session being deleted, measured off the main actor.
    @State private var deletingBytes: Int64?

    func body(content: Content) -> some View {
        content
            .alert("Rename Session", isPresented: isPresent(\.renaming), presenting: model.shell.renaming) { item in
                TextField("Name", text: $draft)
                    .accessibilityIdentifier("rename-field")
                Button("Rename") { model.rename(item, to: draft) }
                    .keyboardShortcut(.defaultAction)
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("A name you set is kept: the program's own title no longer replaces it.")
            }
            .onChange(of: model.shell.renaming?.id) { draft = model.shell.renaming?.title ?? "" }
            .alert(
                stopTitle, isPresented: isPresent(\.stopping), presenting: model.shell.stopping
            ) { request in
                Button(request.forced ? "Force Stop" : "Stop", role: .destructive) {
                    request.forced ? model.forceStop(request.item) : model.stop(request.item)
                }
                Button("Cancel", role: .cancel) {}
            } message: { request in
                Text(
                    request.forced
                        ? "The process and everything it started end now."
                        : "The program is asked to exit (Ctrl+C for an agent, hang-up for a shell); "
                            + "if it is still running after 4 seconds, it and everything it started are ended.")
            }
            .alert(
                closeTitle, isPresented: isPresent(\.closingLive), presenting: model.shell.closingLive
            ) { item in
                Button("Close", role: .destructive) { model.stopAndArchive(item) }
                    .keyboardShortcut(.defaultAction)
                Button("Cancel", role: .cancel) {}
            } message: { item in
                Text(Self.closeMessage(item))
            }
            .alert(
                "Close the group “\(model.shell.closingTabGroup?.name ?? "")”?",
                isPresented: isPresent(\.closingTabGroup), presenting: model.shell.closingTabGroup
            ) { request in
                Button("Close Group", role: .destructive) { model.closeTabGroupNow(request.group, in: request.project) }
                    .keyboardShortcut(.defaultAction)
                Button("Cancel", role: .cancel) {}
            } message: { request in
                Text(Self.closeGroupMessage(request))
            }
            .alert(deleteTitle, isPresented: isPresent(\.deleting), presenting: model.shell.deleting) { item in
                Button("Delete", role: .destructive) { model.delete(item) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text(deleteMessage)
            }
            .task(id: model.shell.deleting?.id) {
                deletingBytes = nil
                guard let id = model.shell.deleting?.id else { return }
                deletingBytes = await model.persistence.recordingBytes(of: [id])
            }
    }

    private var stopTitle: String {
        guard let request = model.shell.stopping else { return "" }
        return "\(request.forced ? "Force stop" : "Stop") “\(request.item.title)”?"
    }

    private var closeTitle: String {
        "Close “\(model.shell.closingLive?.title ?? "")”?"
    }

    /// What closing a live session does (F6): the stop of the Stop dialog,
    /// then History.
    static func closeMessage(_ item: SessionItem) -> String {
        let program = item.provider == .shell ? "The shell" : item.provider.displayName
        let after =
            item.provider == .shell
            ? "The session moves to History with its output."
            : "The session moves to History, where Resume continues the conversation."
        return "\(program) is asked to exit; if it is still running after 4 seconds, it and everything it "
            + "started are ended. \(after)"
    }

    /// Deleting a group of projects (phase 22, F40): nothing but the group goes.
    static func deleteProjectGroupMessage(count: Int) -> String {
        let projects = count == 1 ? "Its project moves" : "Its \(count) projects move"
        return "\(projects) to Projects. No project, session or file is closed or deleted."
    }

    /// As closing a live session says (F6), for the group's running ones (F29).
    static func closeGroupMessage(_ request: ShellState.ClosingTabGroup) -> String {
        let name = request.name.isEmpty ? "the group" : request.name
        let sessions = request.running == 1 ? "1 session in \(name) runs" : "\(request.running) sessions in \(name) run"
        return "\(sessions). Closing stops them and moves them to History."
    }

    private var deleteTitle: String {
        "Delete “\(model.shell.deleting?.title ?? "")”?"
    }

    /// The history goes with the session; its size is stated once measured
    /// (`UX.md`, "Closing, archiving, stopping": delete history).
    private var deleteMessage: String {
        let recording =
            if let bytes = deletingBytes, bytes > 0 {
                "its terminal recordings (\(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)) on disk)"
            } else {
                "its terminal output"
            }
        return "The session, its event log and \(recording) are deleted. A resumed agent conversation of the CLI "
            + "itself is not touched, nor are the files in the project folder."
    }

    private func isPresent<Value>(_ path: ReferenceWritableKeyPath<ShellState, Value?>) -> Binding<Bool> {
        Binding(
            get: { model.shell[keyPath: path] != nil },
            set: { if !$0 { model.shell[keyPath: path] = nil } })
    }
}

struct ProjectDialogs: ViewModifier {
    @Bindable var model: AppModel
    @State private var draft = ""
    /// The recordings of the project's sessions, measured off the main actor.
    @State private var removingBytes: Int64?

    func body(content: Content) -> some View {
        content
            .alert("Rename Project", isPresented: isPresent(\.renamingProject), presenting: model.shell.renamingProject)
        {
            id in
            TextField("Name", text: $draft)
            Button("Rename") { model.projects.rename(id, to: draft) }
                .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) {}
        }
            .onChange(of: model.shell.renamingProject) {
                draft = model.projects.project(model.shell.renamingProject)?.name ?? ""
            }
            .modifier(DeleteProjectGroupDialog(model: model))
            .sheet(isPresented: isPresent(\.hidingUntilProject)) {
                if let id = model.shell.hidingUntilProject, let project = model.projects.project(id) {
                    HideUntilSheet(model: model, project: project)
                }
            }
            .alert(removeTitle, isPresented: isPresent(\.removingProject), presenting: model.shell.removingProject) {
                id in
                if liveSessions > 0 || unsavedFiles > 0 {
                    Button("OK", role: .cancel) {}
                } else {
                    Button("Remove", role: .destructive) { model.removeProject(id) }
                    Button("Cancel", role: .cancel) {}
                }
            } message: { _ in
                Text(removeMessage)
            }
            .task(id: model.shell.removingProject) {
                removingBytes = nil
                guard let id = model.shell.removingProject else { return }
                removingBytes = await model.persistence.recordingBytes(of: model.sessions(of: id).map(\.id))
            }
    }

    private var removingID: ProjectID? { model.shell.removingProject }

    private var liveSessions: Int { removingID.map(model.liveSessionCount) ?? 0 }

    private var unsavedFiles: Int { removingID.map { model.unsavedDocuments(of: $0).count } ?? 0 }

    private var removeTitle: String {
        let name = model.projects.project(removingID)?.name ?? ""
        if liveSessions > 0 { return "“\(name)” has running sessions" }
        if unsavedFiles > 0 { return "“\(name)” has unsaved files" }
        return "Remove “\(name)” from the list?"
    }

    private var removeMessage: String {
        guard let id = removingID else { return "" }
        if liveSessions > 0 {
            return "Stop its \(liveSessions == 1 ? "running session" : "\(liveSessions) running sessions") first."
        }
        if unsavedFiles > 0 {
            return "Save or close its \(unsavedFiles == 1 ? "unsaved file" : "\(unsavedFiles) unsaved files") first."
        }
        let finished = model.sessions(of: id).count
        let recordings =
            if let bytes = removingBytes, bytes > 0 {
                ", with \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)) of terminal recordings,"
            } else {
                ""
            }
        let sessions =
            finished == 0
            ? ""
            : " Its \(finished == 1 ? "finished session is" : "\(finished) finished sessions are")\(recordings) deleted with it."
        return "The folder and its files are not touched.\(sessions)"
    }

    private func isPresent(_ path: ReferenceWritableKeyPath<ShellState, ProjectID?>) -> Binding<Bool> {
        Binding(
            get: { model.shell[keyPath: path] != nil },
            set: { if !$0 { model.shell[keyPath: path] = nil } })
    }
}

/// Hide Until ▸ Custom… (phase 16, F10): a date and a time; a moment already
/// past keeps Hide off and says why.
struct HideUntilSheet: View {
    let model: AppModel
    let project: Project
    @State private var moment: Date
    @Environment(\.dismiss) private var dismiss

    init(model: AppModel, project: Project) {
        self.model = model
        self.project = project
        _moment = State(initialValue: HideUntilChoice.tomorrowMorning(after: model.time.now().wall))
    }

    var body: some View {
        let isPast = moment <= model.time.now().wall
        VStack(alignment: .leading, spacing: DesignTokens.space12) {
            Text("Hide “\(project.name)” until")
                .font(DesignTokens.bodyStrongFont)
            Text("Its row comes back at this moment. Its sessions keep running, and a waiting agent still reaches you.")
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            DatePicker("Moment", selection: $moment, displayedComponents: [.date, .hourAndMinute])
                .labelsHidden()
                .accessibilityIdentifier("hide-until-moment")
            if isPast {
                Text("This moment has passed. Choose a later one.")
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.statusError)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Hide") {
                    model.hide(project.id, until: moment)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(isPast)
            }
        }
        .padding(DesignTokens.space16 + DesignTokens.space4)
        .frame(width: 380)
    }
}

extension View {
    /// Closing or reverting a file with unsaved changes (06.6).
    func documentDialogs(model: AppModel) -> some View {
        modifier(DocumentDialogs(model: model))
    }
}

/// A file with unsaved changes is never closed or reverted without a
/// choice (06.6). With save as you type (phase 10) closing asks only about
/// a file that could not be written: a conflict or a failed write.
struct DocumentDialogs: ViewModifier {
    @Bindable var model: AppModel

    func body(content: Content) -> some View {
        content
            .alert(
                closingTitle, isPresented: isPresent(\.closingDocument), presenting: model.shell.closingDocument
            ) { document in
                if model.editorSettings.autosave {
                    Button("Keep Open", role: .cancel) {}
                    Button("Close Without Saving", role: .destructive) { model.closeDiscarding(document) }
                } else {
                    Button("Save") {
                        Task {
                            if await document.save() == .saved { model.closeDiscarding(document) }
                        }
                    }
                    .keyboardShortcut(.defaultAction)
                    Button("Don't Save", role: .destructive) { model.closeDiscarding(document) }
                    Button("Keep Editing", role: .cancel) {}
                }
            } message: { document in
                if model.editorSettings.autosave {
                    Text(
                        "\(document.relativePath): \(document.unwrittenReason). Closing it now loses your changes; "
                            + "Keep Open lets you choose in the editor's banner.")
                } else {
                    Text("\(document.relativePath) has unsaved changes. If you don't save them, they are lost.")
                }
            }
            .alert(
                "Revert “\(model.shell.revertingDocument?.fileName ?? "")” to the opened version?",
                isPresented: isPresent(\.revertingDocument), presenting: model.shell.revertingDocument
            ) { document in
                Button("Revert", role: .destructive) { Task { await document.revertToOpened() } }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text(
                    "The text goes back to what the file had when you opened it and is saved. "
                        + "Undo does not reach past this.")
            }
            .alert(
                "Discard the unsaved changes to “\(model.shell.discardingDocument?.fileName ?? "")”?",
                isPresented: isPresent(\.discardingDocument), presenting: model.shell.discardingDocument
            ) { document in
                Button("Discard Changes", role: .destructive) { Task { await document.load() } }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text(
                    "The text goes back to what the file has on disk; nothing is written. "
                        + "Undo does not reach past this.")
            }
    }

    private var closingTitle: String {
        let name = model.shell.closingDocument?.fileName ?? ""
        return model.editorSettings.autosave ? "“\(name)” could not be saved" : "Save the changes to “\(name)”?"
    }

    private func isPresent(_ keyPath: ReferenceWritableKeyPath<ShellState, TextDocument?>) -> Binding<Bool> {
        Binding(
            get: { model.shell[keyPath: keyPath] != nil },
            set: { if !$0 { model.shell[keyPath: keyPath] = nil } })
    }
}

/// Delete Group… of a group with projects (phase 22, F40): asked once.
private struct DeleteProjectGroupDialog: ViewModifier {
    let model: AppModel

    func body(content: Content) -> some View {
        content.alert(
            "Delete the group “\(model.shell.deletingProjectGroup ?? "")”?",
            isPresented: Binding(
                get: { model.shell.deletingProjectGroup != nil },
                set: { if !$0 { model.shell.deletingProjectGroup = nil } }),
            presenting: model.shell.deletingProjectGroup
        ) { name in
            Button("Delete Group", role: .destructive) { model.projects.deleteGroup(name) }
            Button("Cancel", role: .cancel) {}
        } message: { name in
            Text(SessionDialogs.deleteProjectGroupMessage(count: model.projects.projectCount(ofGroup: name)))
        }
    }
}
