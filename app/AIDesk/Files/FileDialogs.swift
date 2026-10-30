import AIDeskCore
import SwiftUI

extension View {
    /// New File…, New Folder…, Rename… and Delete… of the file tree (phase 11).
    func fileDialogs(model: AppModel) -> some View {
        modifier(FileDialogs(model: model))
    }
}

/// The file tree's dialogs: a name for a new item or a rename, the move to
/// the Trash confirmed, and what could not be done. As the session dialogs,
/// native alerts.
struct FileDialogs: ViewModifier {
    @Bindable var model: AppModel
    @State private var draft = ""

    func body(content: Content) -> some View {
        content
            .alert(nameTitle, isPresented: isNaming, presenting: model.shell.fileRequest) { request in
                TextField(request.kind == .rename ? "New name" : "Name", text: $draft)
                    .accessibilityIdentifier("file-name-field")
                Button(request.kind == .rename ? "Rename" : "Create") {
                    switch request.kind {
                    case .rename: model.renameItem(request, to: draft)
                    default: model.createItem(request, named: draft)
                    }
                }
                .keyboardShortcut(.defaultAction)
                Button("Cancel", role: .cancel) {}
            } message: { request in
                Text(
                    request.kind == .rename
                        ? "An open file's tab follows the new name."
                        : "A / makes the folders on the way (Rules/Discount.php).")
            }
            .onChange(of: model.shell.fileRequest) {
                guard let request = model.shell.fileRequest else { return }
                draft = request.kind == .rename ? (request.path as NSString).lastPathComponent : ""
            }
            .alert(deleteTitle, isPresented: isDeleting, presenting: model.shell.fileRequest) { request in
                Button("Move to Trash", role: .destructive) { model.trashItem(request) }
                Button("Cancel", role: .cancel) {}
            } message: { request in
                Text(deleteMessage(request))
            }
            .alert(
                "Not done", isPresented: problemShown, presenting: model.shell.fileActionProblem
            ) { _ in
                Button("OK", role: .cancel) {}
            } message: { problem in
                Text(problem)
            }
    }

    private var nameTitle: String {
        guard let request = model.shell.fileRequest else { return "" }
        let folder = model.fileTree.flatMap { LocalFileWorkspace.relativePath(request.path, in: $0.root) } ?? ""
        switch request.kind {
        case .newFile: return folder.isEmpty ? "New File" : "New File in \(folder)"
        case .newFolder: return folder.isEmpty ? "New Folder" : "New Folder in \(folder)"
        case .rename: return "Rename “\((request.path as NSString).lastPathComponent)”"
        case .delete: return ""
        }
    }

    private var deleteTitle: String {
        "Move “\((model.shell.fileRequest?.path ?? "") as NSString).lastPathComponent)” to the Trash?"
    }

    private func deleteMessage(_ request: FileRequest) -> String {
        let what =
            switch request.itemCount {
            case .some(let count) where count > 0: "The folder and its \(count) items go"
            case .some: "The empty folder goes"
            case .none: "The file goes"
            }
        return what + " to the Trash; Put Back in Finder returns it. An open file is saved first and its tab closes; "
            + "if it cannot be saved, nothing moves."
    }

    private var isNaming: Binding<Bool> {
        Binding(
            get: { model.shell.fileRequest.map { $0.kind != .delete } ?? false },
            set: { if !$0 { model.shell.fileRequest = nil } })
    }

    private var isDeleting: Binding<Bool> {
        Binding(
            get: { model.shell.fileRequest?.kind == .delete },
            set: { if !$0 { model.shell.fileRequest = nil } })
    }

    private var problemShown: Binding<Bool> {
        Binding(
            get: { model.shell.fileActionProblem != nil },
            set: { if !$0 { model.shell.fileActionProblem = nil } })
    }
}
