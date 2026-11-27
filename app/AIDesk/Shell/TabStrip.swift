import AIDeskCore
import SwiftUI

/// One row of the selected project's tabs (03.2, 03.3): it never wraps.
/// Arrows and horizontal scrolling reach the tabs that do not fit, and the
/// permanent "All N" button lists every session. The active tab is scrolled
/// into view whenever it changes, including after a choice in the popup.
/// Tabs are plain buttons; only the panes hold terminal views.
///
/// Drawn as the IDE's Islands tabs (14.7): pills in a `tabRowHeight` row with
/// a `separator` under it. The new-session `+` follows the last tab, as in
/// the IDE (F7): the row is only as wide as its tabs until they fill it.
struct TabStrip: View {
    let model: AppModel
    let project: Project
    @State private var position = ScrollPosition(idType: SessionID.self)
    @State private var edges = ScrollEdges()
    /// The tab being dragged, set when the drag begins (F17). A drag has no
    /// end to report, so what the row shows follows `slot` only.
    @State private var dragged: SessionID?
    /// Where the dragged tab would land, while the pointer is over the row.
    @State private var slot: DropSlot?
    /// As wide as the tab that will land in the gap, measured when the drag
    /// begins: while lifted, that tab is laid out with no width.
    @State private var gapWidth: CGFloat = 150
    @State private var rows = ReorderRows<SessionID>()
    /// The collapsed chips on screen, for a drop onto one (F29).
    @State private var chipFrames: [TabGroup.ID: ClosedRange<CGFloat>] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated private static let space = "tab-row"

    /// `before` nil is after the last tab; `into` a collapsed group's chip.
    private struct DropSlot: Equatable {
        var before: SessionID?
        var into: TabGroup.ID?
    }

    struct ScrollEdges: Equatable {
        var offset: CGFloat = 0
        var visibleWidth: CGFloat = 0
        var contentWidth: CGFloat = 0
        var canGoBack: Bool { offset > 1 }
        var canGoForward: Bool { offset + visibleWidth < contentWidth - 1 }
    }

    var body: some View {
        // Chips and the tabs of expanded groups (F29); a collapsed group's tabs are not laid out.
        let strip = model.tabStrip(of: project.id)
        let shown = strip.compactMap { entry -> SessionID? in
            if case .tab(let id, _) = entry { return id }
            return nil
        }
        let active = model.activeSession(of: project.id)?.id
        let grouping = model.tabGrouping(of: project.id)
        let groupEnds = Self.groupEnds(strip)
        HStack(spacing: 2) {
            ScrollArrow(symbol: "chevron.left", label: "Scroll Tabs Left", enabled: edges.canGoBack) {
                position.scrollTo(x: max(0, edges.offset - edges.visibleWidth * 0.8))
            }
            .accessibilityIdentifier("tabs-scroll-left")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(strip, id: \.stripID) { entry in
                        switch entry {
                        case .chip(let group, let members):
                            TabGroupChip(
                                model: model, project: project.id, group: group, members: members,
                                isDropTarget: slot?.into == group.id
                            )
                            .overlay(alignment: .bottom) {
                                if !group.isCollapsed { TabGroupLine(color: group.color, startsGroup: true) }
                            }
                            .onGeometryChange(for: CGRect.self) {
                                $0.frame(in: .named(Self.space))
                            } action: { frame in
                                chipFrames[group.id] = group.isCollapsed ? frame.minX...frame.maxX : nil
                            }
                            .onDisappear { chipFrames[group.id] = nil }
                        case .tab(let id, let groupID):
                            if let item = model.session(id) {
                                tabButton(
                                    item, active: active, last: shown.last,
                                    line: groupID.flatMap { grouping.groups[$0]?.color },
                                    endsGroup: groupEnds.contains(id))
                            }
                        }
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: slot)
                .scrollTargetLayout()
            }
            .frame(maxWidth: edges.contentWidth > 0 ? edges.contentWidth : nil)
            .layoutPriority(1)
            .scrollPosition($position)
            .onScrollGeometryChange(for: ScrollEdges.self) { geometry in
                ScrollEdges(
                    offset: geometry.contentOffset.x, visibleWidth: geometry.containerSize.width,
                    contentWidth: geometry.contentSize.width)
            } action: { _, new in
                edges = new
            }
            .coordinateSpace(.named(Self.space))
            .onDrop(
                of: [ReorderDrag.tabType],
                delegate: ReorderDropDelegate(
                    isDragging: { dragged != nil },
                    update: { point in
                        guard let dragged else { return false }
                        if let chip = chipFrames.first(where: { $0.value.contains(point.x) })?.key {
                            // Onto a collapsed chip: the tab joins that group at its end.
                            slot = DropSlot(before: nil, into: chip)
                        } else {
                            slot = DropSlot(
                                before: Reorder.target(
                                    at: Double(point.x), rows: shown, spans: rows.spans, moving: dragged))
                        }
                        scrollAtEdges(point.x)
                        return true
                    },
                    exited: { slot = nil },
                    drop: {
                        defer {
                            slot = nil
                            dragged = nil
                        }
                        guard let dragged, let slot, let item = model.session(dragged) else { return false }
                        if let group = slot.into {
                            model.dropTab(item, into: group)
                        } else {
                            model.moveTab(item, before: slot.before)
                        }
                        return true
                    })
            )
            .accessibilityIdentifier("tab-strip")
            NewSessionMenu(model: model)
                .fixedSize()
            Spacer(minLength: 0)
            ScrollArrow(symbol: "chevron.right", label: "Scroll Tabs Right", enabled: edges.canGoForward) {
                position.scrollTo(
                    x: min(edges.contentWidth - edges.visibleWidth, edges.offset + edges.visibleWidth * 0.8))
            }
            .accessibilityIdentifier("tabs-scroll-right")
            TabOverviewButton(model: model)
                .fixedSize()
            AllSessionsButton(model: model, project: project)
                .fixedSize()
        }
        .padding(.horizontal, 4)
        .frame(height: DesignTokens.tabRowHeight)
        .separatorBelow()
        .onChange(of: active, initial: true) { _, id in
            guard let id else { return }
            // After the row has its new tab laid out.
            Task { @MainActor in withAnimation(.easeOut(duration: 0.15)) { position.scrollTo(id: id) } }
        }
        .onChange(of: model.keyboardTabMove) { _, move in
            guard let move else { return }
            Task { @MainActor in position.scrollTo(id: move.tab) }
        }
    }

    /// The last tab of each expanded group: its line ends there.
    static func groupEnds(_ strip: [TabGrouping.StripItem]) -> Set<SessionID> {
        var ends: Set<SessionID> = []
        for (index, entry) in strip.enumerated() {
            guard case .tab(let id, let group?) = entry else { continue }
            let next = strip.indices.contains(index + 1) ? strip[index + 1] : nil
            if case .tab(_, let nextGroup)? = next, nextGroup == group { continue }
            ends.insert(id)
        }
        return ends
    }

    /// One tab, lifted out of the row while it is dragged, with its group's line.
    private func tabButton(
        _ item: SessionItem, active: SessionID?, last: SessionID?, line: TabGroupColor?, endsGroup: Bool
    ) -> some View {
        // In a drag the tab leaves its place and the others open a gap.
        let isLifted = slot != nil && item.id == dragged
        let isActive = item.id == active
        return TabButton(
            model: model, item: item, isActive: isActive,
            isInSecondPane: item.id == model.secondarySession?.id, groupColor: line
        )
        .overlay(alignment: .bottom) {
            // The selected tab's open outline goes round it in place of the line.
            if let line, !isActive { TabGroupLine(color: line, endsGroup: endsGroup) }
        }
        .frame(width: isLifted ? 0 : nil)
        .opacity(isLifted ? 0 : 1)
        .clipped()
        .padding(.leading, slot?.before == item.id && slot?.into == nil ? gapWidth : 0)
        .padding(.trailing, slot == DropSlot(before: nil) && item.id == last ? gapWidth : 0)
        .onDrag {
            dragged = item.id
            if let span = rows.spans[item.id] { gapWidth = CGFloat(span.upperBound - span.lowerBound) }
            return ReorderDrag.itemProvider(of: ReorderDrag.tabType)
        }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named(Self.space))
        } action: { frame in
            rows.set(item.id, frame.minX, frame.maxX)
        }
        .onDisappear { rows.spans[item.id] = nil }
    }

    private func scrollAtEdges(_ x: CGFloat) {
        if x < ReorderDrag.edge, edges.canGoBack {
            position.scrollTo(x: max(0, edges.offset - ReorderDrag.scrollStep))
        } else if x > edges.visibleWidth - ReorderDrag.edge, edges.canGoForward {
            position.scrollTo(x: min(edges.contentWidth - edges.visibleWidth, edges.offset + ReorderDrag.scrollStep))
        }
    }
}

extension TabGrouping.StripItem {
    /// A stable identity in the strip: a chip by its group, a tab by its session.
    var stripID: String {
        switch self {
        case .chip(let group, _): "group-\(group.id)"
        case .tab(let id, _): "tab-\(id)"
        }
    }
}

/// A tab's group entries (F29): Add Tab to Group ▸ New Group / the
/// project's groups, and Remove from Group.
@MainActor
enum TabGroupMenu {
    @MenuBuilder
    static func entries(model: AppModel, item: SessionItem) -> [MenuEntry] {
        let own = model.tabGrouping(of: item.projectID).group(of: item.id)
        let others = model.tabGroups(of: item.projectID).filter { $0.id != own?.id }
        MenuEntry.submenu("Add Tab to Group") {
            MenuEntry.button("New Group", shortcut: TabGroupMenu.newGroupShortcut, identifier: "tab-new-group") {
                model.addTabToNewGroup(item)
            }
            if !others.isEmpty { MenuEntry.divider }
            for group in others {
                MenuEntry.button(group.name.isEmpty ? "\(group.color.displayName) group" : group.name) {
                    model.addTab(item, to: group.id)
                }
            }
        }
        MenuEntry.button("Remove from Group", isEnabled: own != nil, identifier: "tab-remove-from-group") {
            model.removeFromGroup(item)
        }
    }

    /// ⌥⇧⌘G: ⇧⌘G stays Find Previous (F33), as in every Mac editor.
    nonisolated static let newGroupShortcut = KeyboardShortcut("g", modifiers: [.option, .shift, .command])
    nonisolated static let collapseShortcut = KeyboardShortcut("g", modifiers: [.option, .command])
    /// ⇧⌘\, as Safari's tab overview (phase 22, F44).
    nonisolated static let overviewShortcut = KeyboardShortcut("\\", modifiers: [.shift, .command])
}

struct ScrollArrow: View {
    let symbol: String
    let label: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.tabHeight)
        }
        .buttonStyle(HoverButtonStyle())
        .disabled(!enabled)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// One tab: a status dot, the agent's mark, the title, cut short with the
/// full name on hover (`UX.md`, "Session tabs"), and a close button (F6:
/// asks while the session runs, then stops it and moves it to History).
/// Double click renames.
/// The dot shows the agent's state (phase 04) and a ring while the session
/// needs the user.
///
/// An Islands tab (`DESIGN-SYSTEM.md`, "Tabs"): the selected tab is a pill
/// with a 1 pt border, in its inactive colours while the window is not key;
/// an unselected tab has no fill until the pointer is over it, and its title
/// is dimmed (`EditorTabs.unselectedAlpha`). The selected tab of a group has
/// no pill: its outline in the group's colour is open at the bottom and bends
/// into the group's line, as in Chrome (F29.3, the user's choice B).
struct TabButton: View {
    let model: AppModel
    let item: SessionItem
    let isActive: Bool
    let isInSecondPane: Bool
    var groupColor: TabGroupColor?
    @State private var isHovered = false
    @Environment(\.appearsActive) private var windowIsKey

    var body: some View {
        let needsAttention = model.attentionItem(of: item) != nil
        Button {
            model.activate(item)
        } label: {
            HStack(spacing: 6) {
                StatusDot(indicator: item.indicator, isUnread: needsAttention)
                AgentMark(provider: item.provider)
                if item.fullAccess { FullAccessMark() }
                Text(item.title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(DesignTokens.textPrimary)
                    .opacity(isActive ? 1 : DesignTokens.tabUnselectedTitleOpacity)
                if isInSecondPane {
                    Image(systemName: "rectangle.righthalf.filled")
                        .imageScale(.small)
                        .foregroundStyle(DesignTokens.textMuted)
                        .help("Shown in the second pane")
                }
            }
            .padding(.leading, 10)
            .padding(.trailing, TabCloseButton.width + 4)
            .frame(minWidth: 96, maxWidth: 190, minHeight: DesignTokens.tabHeight, alignment: .leading)
            .background {
                if isActive, let groupColor {
                    GroupTabOutline()
                        .stroke(
                            groupColor.token,
                            style: StrokeStyle(lineWidth: DesignTokens.strokeFocus, lineCap: .round, lineJoin: .round)
                        )
                        .frame(height: DesignTokens.tabHeight)
                } else {
                    TabShape(fill: fill, border: border)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(ReorderRowButtonStyle())
        // Below the overlay: a double click on the × only closes.
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.shell.renaming = item })
        // On the tab's own button, not on what holds it and the close button
        // (the overlay): the tab stays a button for VoiceOver and the UI tests.
        .accessibilityIdentifier("tab")
        .accessibilityLabel(item.title)
        .accessibilityValue(
            "\(item.provider.displayName)\(item.fullAccess ? ", Full Access" : ""), \(item.statusLine)"
                + (needsAttention ? ", needs attention" : "")
                + (isActive ? ", selected" : "")
        )
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .overlay(alignment: .trailing) {
            TabCloseButton(title: item.title, isEmphasized: isActive || isHovered) { model.closeSession(item) }
                .padding(.trailing, 4)
        }
        .padding(.horizontal, DesignTokens.tabSpacing)
        .onHover { isHovered = $0 }
        .help(
            "\(item.title)\n\(item.provider.displayName)\(item.fullAccess ? " · Full Access: no sandbox, no approvals" : "")"
                + " · \(item.statusLine)"
        )
        .islandContextMenu(model: model) {
            SessionActions.entries(model: model, item: item)
            MenuEntry.divider
            MenuEntry.button("Show in Split", isEnabled: !isInSecondPane) { model.showInSecondPane(item) }
            MenuEntry.divider
            TabGroupMenu.entries(model: model, item: item)
            MenuEntry.divider
            MenuEntry.button("Show Tab Overview", shortcut: TabGroupMenu.overviewShortcut) {
                model.toggleTabOverview()
            }
            MenuEntry.divider
            MenuEntry.button(
                "Move Tab Left", shortcut: KeyboardShortcut("[", modifiers: [.shift, .option, .command]),
                isEnabled: model.tabStep(of: item, left: true) != nil
            ) { model.moveTab(item, left: true) }
            MenuEntry.button(
                "Move Tab Right", shortcut: KeyboardShortcut("]", modifiers: [.shift, .option, .command]),
                isEnabled: model.tabStep(of: item, left: false) != nil
            ) { model.moveTab(item, left: false) }
        }
        .id(item.id)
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

/// The selected tab of a group (F29.3, B): its sides and rounded top, open
/// at the bottom, where rounded feet of `tabRadius` turn outwards into the
/// group's line. Stroked with `strokeFocus`; the feet reach past the tab's
/// pill into the spacing around it, where the line runs.
struct GroupTabOutline: Shape {
    func path(in rect: CGRect) -> Path {
        let inset = DesignTokens.strokeFocus / 2
        let radius = DesignTokens.tabRadius
        let left = rect.minX + inset
        let right = rect.maxX - inset
        let top = rect.minY + inset
        let bottom = rect.maxY - inset
        var path = Path()
        path.move(to: CGPoint(x: left - radius, y: bottom))
        path.addQuadCurve(to: CGPoint(x: left, y: bottom - radius), control: CGPoint(x: left, y: bottom))
        path.addLine(to: CGPoint(x: left, y: top + radius))
        path.addQuadCurve(to: CGPoint(x: left + radius, y: top), control: CGPoint(x: left, y: top))
        path.addLine(to: CGPoint(x: right - radius, y: top))
        path.addQuadCurve(to: CGPoint(x: right, y: top + radius), control: CGPoint(x: right, y: top))
        path.addLine(to: CGPoint(x: right, y: bottom - radius))
        path.addQuadCurve(to: CGPoint(x: right + radius, y: bottom), control: CGPoint(x: right, y: bottom))
        return path
    }
}

/// The × of a tab, as the IDE's: muted, stronger on the selected or hovered
/// tab, with a round hover fill of its own.
struct TabCloseButton: View {
    static let width: CGFloat = 16
    let title: String
    let isEmphasized: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(DesignTokens.disclosureFont)
                .foregroundStyle(isHovered || isEmphasized ? DesignTokens.textMuted : DesignTokens.textSecondary)
                .frame(width: Self.width, height: Self.width)
                .background {
                    if isHovered { Circle().fill(DesignTokens.tabHoverBackground) }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Close Session (⌘W)")
        .accessibilityLabel("Close \(title)")
        .accessibilityIdentifier("tab-close")
    }
}

/// The pill of a tab: `tabHeight` high, `tabRadius` round, a 1 pt border.
struct TabShape: View {
    let fill: AnyShapeStyle?
    let border: AnyShapeStyle?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DesignTokens.tabRadius, style: .continuous)
        ZStack {
            if let fill { shape.fill(fill) }
            if let border { shape.strokeBorder(border, lineWidth: DesignTokens.strokeHairline) }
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

/// The agent of a tab or a session row (phase 21, F36): the Claude Code and
/// Codex logos at `agentLogoSize`, the shell's "$" at `shellMarkFont`.
struct AgentMark: View {
    let provider: SessionProvider

    var body: some View {
        Group {
            if let logo = provider.logo {
                Image(logo)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: DesignTokens.agentLogoSize, height: DesignTokens.agentLogoSize)
            } else {
                Text(provider.mark)
                    .font(DesignTokens.shellMarkFont)
                    .foregroundStyle(provider.markColor)
                    .frame(minWidth: DesignTokens.agentLogoSize)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The amber shield of a "Codex — Full Access" tab (phase 21, F31).
struct FullAccessMark: View {
    var body: some View {
        Image(systemName: "exclamationmark.shield")
            .font(DesignTokens.secondaryFont)
            .foregroundStyle(DesignTokens.statusWarning)
            .accessibilityHidden(true)
    }
}

extension SessionProvider {
    /// The asset of the agent's logo; nil for the shell.
    var logo: String? {
        switch self {
        case .shell: nil
        case .claude: "AgentClaude"
        case .codex: "AgentCodex"
        }
    }

    /// A short mark that tells the agents apart in a tab, as in the mockup.
    var mark: String {
        switch self {
        case .shell: "$"
        case .claude: "✳"
        case .codex: "›"
        }
    }

    /// The mark's colour (phase 11, P4.A): Claude Code orange, Codex teal,
    /// the shell green. The mark itself still tells them apart.
    var markColor: ThemeColor {
        switch self {
        case .shell: DesignTokens.mark4
        case .claude: DesignTokens.mark2
        case .codex: DesignTokens.mark5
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
