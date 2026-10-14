import AIDeskCore
import AppKit
import SwiftUI

/// The main window (`UX.md`, "Window"): projects on the left, the selected
/// project with its tab row and terminals in the centre, the side panel on
/// the right (session details and diagnostics now, the file tree in phase 06).
///
/// The minimum size is 1000 × 680 points (`UX.md`); at that size the three
/// columns fit at their minimum widths, and the side panel steps aside while
/// two terminals share the centre (03.10).
struct MainWindowView: View {
    @Bindable var model: AppModel

    static let minimumSize = CGSize(width: 1000, height: 680)

    var body: some View {
        HSplitView {
            if model.shell.isSidebarVisible {
                ProjectSidebar(model: model)
                    .frame(minWidth: 200, idealWidth: 240, maxWidth: 360)
            }
            WorkspaceView(model: model)
                .frame(minWidth: 480, maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .textBackgroundColor))
                .layoutPriority(1)
            if model.shell.isSidePanelShown(split: model.isSplitOpen) {
                SidePanel(model: model)
                    .frame(minWidth: 220, idealWidth: 260, maxWidth: 420)
            }
        }
        .frame(minWidth: Self.minimumSize.width, minHeight: Self.minimumSize.height)
        .background(WindowFocusObserver(shell: model.shell))
        .sessionDialogs(model: model)
        .projectDialogs(model: model)
    }
}

/// The centre column: the selected project's header, tab row and terminals.
struct WorkspaceView: View {
    let model: AppModel

    var body: some View {
        if let project = model.selectedProject {
            VStack(spacing: 0) {
                ProjectHeader(model: model, project: project)
                Divider()
                TabStrip(model: model, project: project)
                Divider()
                TerminalDeck(model: model, project: project)
            }
        } else {
            NoProjectView(model: model)
        }
    }
}

/// The first launch, or every project removed.
struct NoProjectView: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text(model.projects.isLoaded ? "Add a project folder to start" : "Loading projects…")
                .font(.title3)
            Text("Sessions start in the project's folder: a shell, Claude Code or Codex.")
                .foregroundStyle(.secondary)
            Button("Add Project…") { ProjectPicker.addProject(to: model) }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("add-project-empty")
                .disabled(!model.projects.isLoaded)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Follows which terminal has the keyboard focus, so the menu commands act
/// on the session of that pane (03.9). `NSWindow.firstResponder` is KVO
/// compliant; only a terminal taking the focus changes the pane, so the
/// popup or a dialog taking it leaves the choice as it was.
struct WindowFocusObserver: NSViewRepresentable {
    let shell: ShellState

    func makeNSView(context: Context) -> FocusObservingView {
        let view = FocusObservingView()
        view.onTerminalFocus = { [weak shell] role in
            if shell?.focusedPane != role { shell?.focusedPane = role }
        }
        return view
    }

    func updateNSView(_ view: FocusObservingView, context: Context) {}
}

final class FocusObservingView: NSView {
    var onTerminalFocus: ((TerminalPaneRole) -> Void)?
    private var observation: NSKeyValueObservation?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observation = window?.observe(\.firstResponder, options: [.new]) { [weak self] window, _ in
            MainActor.assumeIsolated {
                guard let view = window.firstResponder as? NSView,
                    let container = view.superview as? TerminalContainerView
                else { return }
                self?.onTerminalFocus?(container.role)
            }
        }
    }
}
