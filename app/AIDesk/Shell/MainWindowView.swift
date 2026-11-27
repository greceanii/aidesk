import AIDeskCore
import AppKit
import SwiftUI

/// The main window (`UX.md`, "Window"; `DESIGN-SYSTEM.md`, "Layout"): the
/// top bar with the project header, then the islands — projects on the left,
/// the selected project's tabs and terminals in the centre, the side panel
/// on the right (session details and diagnostics now, the file tree in phase
/// 06) — then the status bar, all on `windowBackground`.
///
/// The gaps between the islands resize them (14.6). The minimum size is
/// 1000 × 680 points (`UX.md`); at that size every island fits at its
/// minimum width, and the side panel steps aside while two terminals share
/// the centre (03.10).
struct MainWindowView: View {
    @Bindable var model: AppModel
    @State private var isFullScreen = false
    /// The width an island had when its gap began to be dragged.
    @State private var dragStart: CGFloat = 0

    static let minimumSize = CGSize(width: 1000, height: 680)

    var body: some View {
        VStack(spacing: 0) {
            TopBar(model: model, isFullScreen: isFullScreen)
            GeometryReader { proxy in
                islands(width: proxy.size.width)
            }
            StatusBar(model: model)
        }
        .background(DesignTokens.windowBackground)
        // The top bar takes the place of the transparent title bar.
        .ignoresSafeArea(.container, edges: .top)
        .frame(minWidth: Self.minimumSize.width, minHeight: Self.minimumSize.height)
        .background(WindowChrome(shell: model.shell, isFullScreen: $isFullScreen))
        .background(WindowFocusObserver(shell: model.shell))
        // Find in Files and Go to File (phase 21, F33): popups over the
        // window, below the top bar and centred on it.
        .overlay(alignment: .top) {
            ZStack(alignment: .top) {
                Color.clear
                    .frame(width: FindInFilesPopup.width, height: 1)
                    .allowsHitTesting(false)
                    .islandPopup(
                        isPresented: model.shell.showsFindInFiles, edge: .bottom, alignsLeading: true,
                        onClose: { model.shell.showsFindInFiles = false },
                        content: { FindInFilesPopup(model: model) }
                    )
                Color.clear
                    .frame(width: GoToFilePopup.width, height: 1)
                    .allowsHitTesting(false)
                    .islandPopup(
                        isPresented: model.shell.showsGoToFile && model.fileSearch != nil, edge: .bottom,
                        alignsLeading: true,
                        onClose: { model.shell.showsGoToFile = false },
                        content: {
                            if let search = model.fileSearch { GoToFilePopup(model: model, search: search) }
                        }
                    )
            }
            .padding(.top, DesignTokens.topBarHeight)
        }
        .sessionDialogs(model: model)
        .projectDialogs(model: model)
        .worktreeDialogs(model: model)
        .documentDialogs(model: model)
        .sheet(
            isPresented: Binding(
                get: { model.shell.worktreeSheet != nil }, set: { if !$0 { model.shell.worktreeSheet = nil } })
        ) {
            if let project = model.projects.project(model.shell.worktreeSheet) {
                WorktreeSheet(model: model, project: project)
            }
        }
    }

    private func islands(width: CGFloat) -> some View {
        let shell = model.shell
        let sidePanelShown = shell.isSidePanelShown(split: model.isSplitOpen)
        let layout = IslandLayout(
            width: width, sidebar: shell.isSidebarVisible ? shell.sidebarWidth : nil,
            sidePanel: sidePanelShown ? shell.sidePanelWidth : nil)
        return HStack(spacing: 0) {
            if let sidebar = layout.sidebar {
                LeftColumn(model: model)
                    .frame(width: sidebar)
                ResizeGap(identifier: "resize-sidebar") {
                    dragStart = sidebar
                } onDrag: { delta in
                    shell.sidebarWidth = layout.sidebarWidth(from: dragStart, by: delta)
                }
            }
            WorkspaceView(model: model, width: layout.workspace)
                .frame(width: layout.workspace)
            if let panel = layout.sidePanel {
                ResizeGap(identifier: "resize-side-panel") {
                    dragStart = panel
                } onDrag: { delta in
                    shell.sidePanelWidth = layout.sidePanelWidth(from: dragStart, by: delta)
                }
                SideColumn(model: model)
                    .frame(width: panel)
            }
        }
        .padding(.horizontal, DesignTokens.islandGap)
        .frame(width: width, alignment: .leading)
        .frame(maxHeight: .infinity)
    }
}

/// The left column (phase 15): the projects island over the Attention
/// island; the gap between them resizes both.
struct LeftColumn: View {
    let model: AppModel
    @State private var dragStart: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let heights = IslandLayout.leftColumnHeights(
                height: proxy.size.height, attention: model.shell.attentionHeight)
            VStack(spacing: 0) {
                ProjectSidebar(model: model)
                    .frame(height: heights.projects)
                    .island()
                ResizeGap(identifier: "resize-attention", axis: .vertical) {
                    dragStart = heights.attention
                } onDrag: { delta in
                    model.shell.attentionHeight = IslandLayout.attentionHeight(
                        height: proxy.size.height, from: dragStart, by: delta)
                }
                AttentionIsland(model: model)
                    .frame(height: heights.attention)
                    .island()
            }
        }
    }
}

/// The centre: the selected project's tab row and terminals, as one island,
/// or as two side by side while the split is open (14.9); above them the
/// editor island while the shown workspace has an open file (phase 06).
struct WorkspaceView: View {
    let model: AppModel
    let width: CGFloat
    @State private var dragStart: CGFloat = 0.5
    @State private var editorDragStart: CGFloat = 0.55

    var body: some View {
        if let project = model.selectedProject {
            let workspace = model.files?.workspace
            let editorShown = model.documents.isEditorShown(for: workspace)
            // The terminals keep one place in the view tree whether or not
            // the editor is shown: in another branch they would be new views,
            // and a new terminal view takes the keyboard focus.
            GeometryReader { proxy in
                let heights = IslandLayout.editorHeights(
                    height: proxy.size.height, fraction: model.shell.editorFraction)
                VStack(spacing: 0) {
                    if let workspace, editorShown {
                        EditorIsland(model: model, workspace: workspace)
                            .frame(height: heights.editor)
                            .island()
                        ResizeGap(identifier: "resize-editor", axis: .vertical) {
                            editorDragStart = model.shell.editorFraction
                        } onDrag: { delta in
                            model.shell.editorFraction = IslandLayout.editorFraction(
                                height: proxy.size.height, from: editorDragStart, by: delta)
                        }
                    }
                    terminals(project)
                        .frame(height: editorShown ? heights.terminal : proxy.size.height)
                }
            }
        } else {
            NoProjectView(model: model)
                .island()
        }
    }

    @ViewBuilder
    private func terminals(_ project: Project) -> some View {
        if model.isSplitOpen {
            let panes = IslandLayout.splitPanes(width: width, fraction: model.shell.splitFraction)
            HStack(spacing: 0) {
                // The left island keeps the tab row; the right one has
                // its pane header on top.
                VStack(spacing: 0) {
                    TabStrip(model: model, project: project)
                    TerminalPane(model: model, project: project, role: .primary, item: model.activeSession)
                        .overlay { tabOverview(project) }
                }
                .frame(width: panes.left)
                .island()
                ResizeGap(identifier: "resize-split") {
                    dragStart = model.shell.splitFraction
                } onDrag: { delta in
                    model.shell.splitFraction = IslandLayout.splitFraction(
                        width: width, from: dragStart, by: delta)
                }
                TerminalPane(model: model, project: project, role: .secondary, item: model.secondarySession)
                    .frame(width: panes.right)
                    .island()
            }
        } else {
            VStack(spacing: 0) {
                TabStrip(model: model, project: project)
                TerminalPane(model: model, project: project, role: .primary, item: model.activeSession)
                    .overlay { tabOverview(project) }
            }
            .island()
        }
    }

    /// Tab Overview (phase 22, F44): over the terminal, which is dimmed; a
    /// click on the dimmed part closes it.
    @ViewBuilder
    private func tabOverview(_ project: Project) -> some View {
        if model.shell.isTabOverviewShown {
            ZStack {
                Rectangle()
                    .fill(DesignTokens.islandBackground.opacity(0.7))
                    .contentShape(Rectangle())
                    .onTapGesture { model.shell.isTabOverviewShown = false }
                    .accessibilityHidden(true)
                TabOverviewSheet(model: model, project: project)
                    .padding(.horizontal, DesignTokens.space20)
                    .padding(.vertical, DesignTokens.space16)
            }
        }
    }
}

/// The first launch, or every project removed.
struct NoProjectView: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "folder.badge.plus")
                .font(DesignTokens.emptyStateIconFont)
                .foregroundStyle(DesignTokens.textMuted)
            Text(model.projects.isLoaded ? "Add a project folder to start" : "Loading projects…")
                .font(DesignTokens.emptyTitleFont)
                .foregroundStyle(DesignTokens.textPrimary)
            Text("Sessions start in the project's folder: a shell, Claude Code or Codex.")
                .foregroundStyle(DesignTokens.textMuted)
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
