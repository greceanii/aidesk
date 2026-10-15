import AIDeskCore
import SwiftUI

/// One row of the selected project's tabs (03.2, 03.3): it never wraps.
/// Arrows and horizontal scrolling reach the tabs that do not fit, and the
/// permanent "All N" button lists every session. The active tab is scrolled
/// into view whenever it changes, including after a choice in the popup.
/// Tabs are plain buttons; only the panes hold terminal views.
///
/// Drawn as the IDE's Islands tabs (14.7): pills in a `tabRowHeight` row with
/// a `separator` under it.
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
        HStack(spacing: 2) {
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
            AllSessionsButton(model: model, project: project)
            NewSessionMenu(model: model)
        }
        .padding(.horizontal, 4)
        .frame(height: DesignTokens.tabRowHeight)
        .separatorBelow()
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
                .frame(width: 22, height: DesignTokens.tabHeight)
        }
        .buttonStyle(HoverButtonStyle())
        .disabled(!enabled)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// One tab: a status dot, the agent's mark and the title, cut short with
/// the full name on hover (`UX.md`, "Session tabs"). Double click renames.
///
/// An Islands tab (`DESIGN-SYSTEM.md`, "Tabs"): the selected tab is a pill
/// with a 1 pt border, in its inactive colours while the window is not key;
/// an unselected tab has no fill until the pointer is over it, and its title
/// is dimmed (`EditorTabs.unselectedAlpha`).
struct TabButton: View {
    let model: AppModel
    let item: SessionItem
    let isActive: Bool
    let isInSecondPane: Bool
    @State private var isHovered = false
    @Environment(\.appearsActive) private var windowIsKey

    var body: some View {
        Button {
            model.activate(item)
        } label: {
            HStack(spacing: 6) {
                StatusDot(status: item.processStatus)
                Text(item.provider.mark)
                    .font(.system(size: DesignTokens.secondaryFontSize, design: .monospaced))
                    .foregroundStyle(DesignTokens.textMuted)
                Text(item.title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(DesignTokens.textPrimary)
                    .opacity(isActive ? 1 : DesignTokens.unselectedTabTitleOpacity)
                if isInSecondPane {
                    Image(systemName: "rectangle.righthalf.filled")
                        .imageScale(.small)
                        .foregroundStyle(DesignTokens.textMuted)
                        .help("Shown in the second pane")
                }
            }
            .padding(.horizontal, 10)
            .frame(minWidth: 96, maxWidth: 190, minHeight: DesignTokens.tabHeight, alignment: .leading)
            .background { TabShape(fill: fill, border: border) }
            .contentShape(Rectangle())
            .padding(.horizontal, DesignTokens.tabSpacing)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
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

    /// The colours of `IslandsTabPainter.getColors`.
    private var fill: AnyShapeStyle? {
        if isActive {
            if windowIsKey { return AnyShapeStyle(DesignTokens.tabSelectedBackground) }
            let inactive = isHovered ? DesignTokens.tabHoverBackground : DesignTokens.tabSelectedInactiveBackground
            return AnyShapeStyle(inactive)
        }
        return isHovered ? AnyShapeStyle(DesignTokens.tabHoverBackground) : nil
    }

    private var border: AnyShapeStyle? {
        guard isActive else { return nil }
        return AnyShapeStyle(windowIsKey ? DesignTokens.tabSelectedBorder : DesignTokens.tabSelectedInactiveBorder)
    }
}

/// The pill of a tab: `tabHeight` high, `tabRadius` round, a 1 pt border.
private struct TabShape: View {
    let fill: AnyShapeStyle?
    let border: AnyShapeStyle?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DesignTokens.tabRadius, style: .continuous)
        ZStack {
            if let fill { shape.fill(fill) }
            if let border { shape.strokeBorder(border, lineWidth: 1) }
        }
        .frame(height: DesignTokens.tabHeight)
    }
}

/// "All N": the popup of the project's sessions (Cmd+E). Always there, even
/// when every tab fits (`UX.md`).
struct AllSessionsButton: View {
    let model: AppModel
    let project: Project

    var body: some View {
        let count = model.sessions(of: project.id).count
        let scope = SessionListScope.project(project.id)
        Button {
            model.shell.toggleSessionList(scope)
        } label: {
            Label {
                Text(verbatim: "All \(count)")
            } icon: {
                Image(systemName: "list.bullet")
            }
            .padding(.horizontal, 8)
            .frame(height: DesignTokens.tabHeight)
        }
        .buttonStyle(HoverButtonStyle(isOn: model.shell.sessionList == scope))
        .help("All sessions of this project (⌘E)")
        .accessibilityIdentifier("all-sessions")
        .islandPopup(
            isPresented: model.shell.sessionList == scope, edge: .bottom,
            onClose: { model.shell.sessionListClosedByOutsideClick() },
            content: { SessionListPopup(model: model, scope: scope) })
    }
}

/// The process state as a coloured dot; the words are in the accessible
/// value of the element that shows it (03.11). The agent states of phase 04
/// will use the same status tokens.
struct StatusDot: View {
    let status: ProcessStatus

    var body: some View {
        let hollow = status == .unknown || status == .notStarted
        Circle()
            .strokeBorder(color, lineWidth: hollow ? 1.2 : 0)
            .background(Circle().fill(hollow ? AnyShapeStyle(.clear) : AnyShapeStyle(color)))
            .frame(width: 7, height: 7)
            .help(status.rawValue)
            .accessibilityHidden(true)
    }

    private var color: ThemeColor {
        switch status {
        case .running: DesignTokens.statusSuccess
        case .starting: DesignTokens.statusWarning
        case .failed: DesignTokens.statusError
        case .ended, .notStarted, .unknown: DesignTokens.statusNeutral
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
