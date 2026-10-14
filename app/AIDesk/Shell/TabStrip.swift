import AIDeskCore
import SwiftUI

/// The selected project's name, folder and actions.
struct ProjectHeader: View {
    let model: AppModel
    let project: Project

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(project.name)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(project.name)
                    .accessibilityIdentifier("project-title")
                HStack(spacing: 6) {
                    Text(project.rootPath.abbreviatingHome)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                        .help(project.rootPath)
                        .accessibilityIdentifier("project-path")
                    if !FileManager.default.directoryExists(atPath: project.rootPath) {
                        // Nothing is recreated: new sessions fail with this reason (`UX.md`, errors).
                        Label("Folder not found", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .accessibilityIdentifier("project-missing")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HeaderToggle(
                symbol: "sidebar.left", label: "Projects", isOn: model.shell.isSidebarVisible,
                identifier: "toggle-sidebar"
            ) { model.shell.isSidebarVisible.toggle() }
            HeaderToggle(
                symbol: "rectangle.split.2x1", label: "Split (⌘D, ⇧⌘D)", isOn: model.isSplitOpen,
                identifier: "toggle-split"
            ) { model.isSplitOpen ? model.closeSplit() : model.openSplit() }
            HeaderToggle(
                symbol: "sidebar.right", label: "Side Panel (⌘B)",
                isOn: model.shell.isSidePanelShown(split: model.isSplitOpen), identifier: "toggle-side-panel"
            ) { model.shell.toggleSidePanel(split: model.isSplitOpen) }
            NewSessionMenu(model: model, label: "Session")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct HeaderToggle: View {
    let symbol: String
    let label: String
    let isOn: Bool
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 22, height: 18)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(isOn ? Color.accentColor : Color.secondary)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "on" : "off")
        .accessibilityIdentifier(identifier)
    }
}

/// "+ Session": a shell, Claude Code or Codex in the project's folder.
struct NewSessionMenu: View {
    let model: AppModel
    var label: String?

    var body: some View {
        Menu {
            Button("Shell") { model.newSession(.shell) }
                .accessibilityIdentifier("new-shell")
            Button("Claude Code") { model.newSession(.claude) }
                .accessibilityIdentifier("new-claude")
            Button("Codex") { model.newSession(.codex) }
                .accessibilityIdentifier("new-codex")
        } label: {
            if let label {
                Label(label, systemImage: "plus")
            } else {
                Image(systemName: "plus")
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("New session in this project (⌘T repeats the current agent)")
        .accessibilityLabel("New Session")
        .accessibilityIdentifier(label == nil ? "new-session-tab" : "new-session")
    }
}

/// One row of the selected project's tabs (03.2, 03.3): it never wraps.
/// Arrows and horizontal scrolling reach the tabs that do not fit, and the
/// permanent "All N" button lists every session. The active tab is scrolled
/// into view whenever it changes, including after a choice in the popup.
/// Tabs are plain buttons; only the panes hold terminal views.
struct TabStrip: View {
    let model: AppModel
    let project: Project
    @State private var position = ScrollPosition(idType: SessionID.self)
    @State private var edges = ScrollEdges()

    struct ScrollEdges: Equatable {
        var offset: CGFloat = 0
        var visibleWidth: CGFloat = 0
        var contentWidth: CGFloat = 0
        var canGoBack: Bool { offset > 1 }
        var canGoForward: Bool { offset + visibleWidth < contentWidth - 1 }
    }

    var body: some View {
        let tabs = model.tabs(of: project.id)
        let active = model.activeSession(of: project.id)?.id
        HStack(spacing: 0) {
            ScrollArrow(symbol: "chevron.left", label: "Scroll Tabs Left", enabled: edges.canGoBack) {
                position.scrollTo(x: max(0, edges.offset - edges.visibleWidth * 0.8))
            }
            .accessibilityIdentifier("tabs-scroll-left")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(tabs) { item in
                        TabButton(
                            model: model, item: item, isActive: item.id == active,
                            isInSecondPane: item.id == model.secondarySession?.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollPosition($position)
            .onScrollGeometryChange(for: ScrollEdges.self) { geometry in
                ScrollEdges(
                    offset: geometry.contentOffset.x, visibleWidth: geometry.containerSize.width,
                    contentWidth: geometry.contentSize.width)
            } action: { _, new in
                edges = new
            }
            .accessibilityIdentifier("tab-strip")
            ScrollArrow(symbol: "chevron.right", label: "Scroll Tabs Right", enabled: edges.canGoForward) {
                position.scrollTo(
                    x: min(edges.contentWidth - edges.visibleWidth, edges.offset + edges.visibleWidth * 0.8))
            }
            .accessibilityIdentifier("tabs-scroll-right")
            Divider()
            AllSessionsButton(model: model, project: project)
            Divider()
            NewSessionMenu(model: model)
                .padding(.horizontal, 8)
        }
        .frame(height: 32)
        .onChange(of: active, initial: true) { _, id in
            guard let id else { return }
            // After the row has its new tab laid out.
            Task { @MainActor in withAnimation(.easeOut(duration: 0.15)) { position.scrollTo(id: id) } }
        }
    }
}

struct ScrollArrow: View {
    let symbol: String
    let label: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 22, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(!enabled)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// One tab: a status dot, the agent's mark and the title, cut short with
/// the full name on hover (`UX.md`, "Session tabs"). Double click renames.
struct TabButton: View {
    let model: AppModel
    let item: SessionItem
    let isActive: Bool
    let isInSecondPane: Bool

    var body: some View {
        Button {
            model.activate(item)
        } label: {
            HStack(spacing: 6) {
                StatusDot(status: item.processStatus)
                Text(item.provider.mark)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                Text(item.title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if isInSecondPane {
                    Image(systemName: "rectangle.righthalf.filled")
                        .imageScale(.small)
                        .foregroundStyle(.secondary)
                        .help("Shown in the second pane")
                }
            }
            .padding(.horizontal, 10)
            .frame(minWidth: 96, maxWidth: 190, minHeight: 30, alignment: .leading)
            .contentShape(Rectangle())
            .background(isActive ? Color.accentColor.opacity(0.12) : .clear)
            .overlay(alignment: .bottom) {
                Rectangle().fill(isActive ? Color.accentColor : .clear).frame(height: 2)
            }
            .overlay(alignment: .trailing) { Divider() }
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.shell.renaming = item })
        .help("\(item.title)\n\(item.provider.displayName) · \(item.stateDescription)")
        .contextMenu {
            SessionActions(model: model, item: item)
            Divider()
            Button("Show in Split") { model.showInSecondPane(item) }
                .disabled(isInSecondPane)
        }
        .id(item.id)
        .accessibilityIdentifier("tab")
        .accessibilityLabel(item.title)
        .accessibilityValue("\(item.provider.displayName), \(item.stateDescription)\(isActive ? ", selected" : "")")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// "All N": the popup of the project's sessions (Cmd+E). Always there, even
/// when every tab fits (`UX.md`).
struct AllSessionsButton: View {
    let model: AppModel
    let project: Project

    var body: some View {
        let count = model.sessions(of: project.id).count
        Button {
            let scope = SessionListScope.project(project.id)
            model.shell.sessionList = model.shell.sessionList == scope ? nil : scope
        } label: {
            Label {
                Text(verbatim: "All \(count)")
            } icon: {
                Image(systemName: "list.bullet")
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help("All sessions of this project (⌘E)")
        .accessibilityIdentifier("all-sessions")
        .popover(isPresented: isPresented, arrowEdge: .bottom) {
            SessionListPopup(model: model, scope: .project(project.id))
        }
    }

    private var isPresented: Binding<Bool> {
        let scope = SessionListScope.project(project.id)
        return Binding(
            get: { model.shell.sessionList == scope },
            set: { if !$0, model.shell.sessionList == scope { model.shell.sessionList = nil } })
    }
}

/// The process state as a coloured dot; the words are in the accessible
/// value of the element that shows it (03.11).
struct StatusDot: View {
    let status: ProcessStatus

    var body: some View {
        Circle()
            .strokeBorder(color, lineWidth: status == .unknown || status == .notStarted ? 1.2 : 0)
            .background(Circle().fill(status == .unknown || status == .notStarted ? .clear : color))
            .frame(width: 7, height: 7)
            .help(status.rawValue)
            .accessibilityHidden(true)
    }

    private var color: Color {
        switch status {
        case .running: .green
        case .starting: .yellow
        case .failed: .red
        case .ended, .notStarted, .unknown: .secondary
        }
    }
}

extension SessionProvider {
    /// A short mark that tells the agents apart in a tab, as in the mockup.
    var mark: String {
        switch self {
        case .shell: "$"
        case .claude: "✳"
        case .codex: "›"
        }
    }
}

extension String {
    /// The user's home directory shown as `~`.
    var abbreviatingHome: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path(percentEncoded: false)
        let trimmed = home.hasSuffix("/") ? String(home.dropLast()) : home
        if self == trimmed { return "~" }
        return hasPrefix(trimmed + "/") ? "~" + dropFirst(trimmed.count) : self
    }
}

extension FileManager {
    func directoryExists(atPath path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
