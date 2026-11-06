import AIDeskCore
import SwiftUI

/// The nine colours of a group: the neutral grey and the eight marks
/// (`DESIGN-SYSTEM.md`), the same in the chip, the line and the panel.
extension TabGroupColor {
    var token: ThemeColor {
        switch self {
        case .grey: DesignTokens.statusNeutral
        case .blue: DesignTokens.mark6
        case .red: DesignTokens.mark1
        case .yellow: DesignTokens.mark3
        case .green: DesignTokens.mark4
        case .pink: DesignTokens.mark8
        case .purple: DesignTokens.mark7
        case .teal: DesignTokens.mark5
        case .orange: DesignTokens.mark2
        }
    }

    var displayName: String { rawValue.capitalized }
}

/// A group's chip before its tabs (phase 21, F29; the user's choice A): a
/// square of its colour and its name. A click collapses or expands it;
/// collapsed, it counts its tabs and keeps the dot of a session that needs
/// the user, so a collapsed group never hides a waiting agent. A right click
/// opens its panel.
struct TabGroupChip: View {
    let model: AppModel
    let project: ProjectID
    let group: TabGroup
    let members: [SessionID]
    var isDropTarget = false
    @State private var isHovered = false

    var body: some View {
        let items = members.compactMap { model.session($0) }
        let urgent = Self.mostUrgent(items, model: model)
        Button {
            model.toggleTabGroup(group.id, in: project)
        } label: {
            HStack(spacing: DesignTokens.space6) {
                RoundedRectangle(cornerRadius: DesignTokens.space2, style: .continuous)
                    .fill(group.color.token)
                    .frame(
                        width: DesignTokens.space8 + DesignTokens.space2,
                        height: DesignTokens.space8 + DesignTokens.space2)
                if !group.name.isEmpty {
                    Text(group.name)
                        .lineLimit(1)
                        .foregroundStyle(DesignTokens.textPrimary)
                }
                if group.isCollapsed {
                    Text(verbatim: "\(items.count)")
                        .font(DesignTokens.secondaryFont)
                        .monospacedDigit()
                        .foregroundStyle(DesignTokens.textSecondary)
                    if let urgent { StatusDot(indicator: urgent.indicator, isUnread: true) }
                }
            }
            .padding(.horizontal, DesignTokens.space8)
            .frame(minHeight: DesignTokens.tabHeight)
            .frame(maxWidth: 190)
            .background {
                TabShape(
                    fill: isHovered || isDropTarget ? AnyShapeStyle(DesignTokens.tabHoverBackground) : nil,
                    border: isDropTarget ? AnyShapeStyle(group.color.token) : nil)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, DesignTokens.tabSpacing)
        .onHover { isHovered = $0 }
        .help(help(items))
        .onSecondaryClick { _ in model.shell.editingTabGroup = group.id }
        .islandPopup(
            isPresented: model.shell.editingTabGroup == group.id, edge: .bottom, alignsLeading: true,
            onClose: { if model.shell.editingTabGroup == group.id { model.shell.editingTabGroup = nil } },
            content: { TabGroupPanel(model: model, project: project, group: group) }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("tab-group-chip")
        .accessibilityLabel(group.name.isEmpty ? "\(group.color.displayName) group" : group.name)
        .accessibilityValue(
            "\(items.count) tabs, \(group.isCollapsed ? "collapsed" : "expanded")"
                + (urgent != nil ? ", needs attention" : "")
        )
        .accessibilityAction(named: group.isCollapsed ? "Expand Group" : "Collapse Group") {
            model.toggleTabGroup(group.id, in: project)
        }
        .accessibilityAction(named: "Edit Group") { model.shell.editingTabGroup = group.id }
    }

    /// The session most in need of the user: the Attention queue's most urgent.
    static func mostUrgent(_ items: [SessionItem], model: AppModel) -> SessionItem? {
        items.compactMap { item in model.attentionItem(of: item).map { (item, $0.reason.urgency) } }
            .max { $0.1 < $1.1 }?.0
    }

    private func help(_ items: [SessionItem]) -> String {
        let title = (group.name.isEmpty ? "\(group.color.displayName) group" : group.name) + " · \(items.count) tabs"
        let lines = items.map { item in
            "\(item.title) — \(item.agentShortDescription ?? item.stateDescription)"
        }
        return ([title] + lines).joined(separator: "\n")
    }
}

/// The chip's panel: the name (focused, Return keeps it), the nine colours,
/// then New Session in Group, Collapse Group, Ungroup and Close Group….
struct TabGroupPanel: View {
    let model: AppModel
    let project: ProjectID
    let group: TabGroup
    @State private var name = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.space8) {
            TextField("Group name", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($nameFocused)
                .onSubmit {
                    model.renameTabGroup(group.id, in: project, to: name)
                    model.shell.editingTabGroup = nil
                }
                .accessibilityIdentifier("tab-group-name")
            HStack(spacing: DesignTokens.space6) {
                ForEach(TabGroupColor.allCases, id: \.self) { color in
                    Button {
                        model.recolorTabGroup(group.id, in: project, to: color)
                    } label: {
                        Circle()
                            .fill(color.token)
                            .frame(width: DesignTokens.space16, height: DesignTokens.space16)
                            .overlay {
                                if color == group.color {
                                    Circle().strokeBorder(DesignTokens.textPrimary, lineWidth: 2).padding(-3)
                                }
                            }
                            .padding(DesignTokens.space2)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(color.displayName)
                    .accessibilityLabel(color.displayName)
                    .accessibilityAddTraits(color == group.color ? .isSelected : [])
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("tab-group-colours")
            VStack(alignment: .leading, spacing: 0) {
                MenuLikeRow(title: "New Session in", identifier: "tab-group-new-session", isMenuTitle: true)
                ForEach(SessionProvider.allCases, id: \.self) { provider in
                    MenuLikeRow(title: "    " + provider.displayName, identifier: "tab-group-new-\(provider.rawValue)")
                    {
                        model.newSession(provider, inGroup: group.id, of: project)
                    }
                }
                MenuLikeRow(
                    title: group.isCollapsed ? "Expand Group" : "Collapse Group", shortcut: "⌥⌘G",
                    identifier: "tab-group-collapse"
                ) {
                    model.shell.editingTabGroup = nil
                    model.toggleTabGroup(group.id, in: project)
                }
                MenuLikeRow(title: "Ungroup", identifier: "tab-group-ungroup") {
                    model.ungroup(group.id, in: project)
                }
                Rectangle().fill(DesignTokens.separator).frame(height: 1).padding(.vertical, DesignTokens.space4)
                MenuLikeRow(title: "Close Group…", identifier: "tab-group-close") {
                    model.closeTabGroup(group.id, in: project)
                }
            }
        }
        .padding(DesignTokens.space8)
        .frame(width: 252)
        .onAppear {
            name = group.name
            nameFocused = true
        }
        .onDisappear {
            // The name typed is kept also when the panel closes another way.
            if TabGroup.cleaned(name) != group.name, model.tabGrouping(of: project).groups[group.id] != nil {
                model.renameTabGroup(group.id, in: project, to: name)
            }
        }
        .onExitCommand { model.shell.editingTabGroup = nil }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tab-group-panel")
    }
}

/// A row of the group's panel drawn as a menu item.
private struct MenuLikeRow: View {
    let title: String
    var shortcut: String?
    let identifier: String
    var isMenuTitle = false
    var action: (() -> Void)?
    @State private var isHovered = false

    var body: some View {
        if isMenuTitle {
            Text(title)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textSecondary)
                .padding(.horizontal, DesignTokens.space6)
                .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
        } else {
            Button {
                action?()
            } label: {
                HStack {
                    Text(title).foregroundStyle(DesignTokens.textPrimary)
                    Spacer()
                    if let shortcut { Text(shortcut).foregroundStyle(DesignTokens.textSecondary) }
                }
                .padding(.horizontal, DesignTokens.space6)
                .frame(maxWidth: .infinity, minHeight: DesignTokens.rowHeight, alignment: .leading)
                .background(RowBackground(isSelected: false, isHovered: isHovered))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .accessibilityIdentifier(identifier)
        }
    }
}

/// The 2 pt line of the group's colour under its chip and its tabs.
struct TabGroupLine: View {
    let color: TabGroupColor

    var body: some View {
        Rectangle()
            .fill(color.token)
            .frame(height: 2)
            .padding(.horizontal, DesignTokens.space4)
            .accessibilityHidden(true)
    }
}
