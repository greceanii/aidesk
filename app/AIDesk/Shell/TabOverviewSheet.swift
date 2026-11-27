import AIDeskCore
import AppKit
import SwiftUI

/// Tab Overview (phase 22, F44, the user's choice E1; ⇧⌘\): a sheet over the
/// workspace with every tab of the project — "Needs you" first, oldest on
/// the left and focused, then each group as a column of dense rows, the
/// tabs without a group last. Typing filters titles, groups and worktrees;
/// the arrows move, Return opens the tab, ⌥Return shows its group expanded
/// in the strip, ⌘⌫ closes the tab, Esc or ⇧⌘\ closes the sheet. Closing
/// without a choice gives the focus back to where it was.
struct TabOverviewSheet: View {
    let model: AppModel
    let project: Project
    @State private var query = ""
    @State private var spot: TabOverview.Spot?
    @State private var expanded: Set<String> = []
    @State private var showsAllNeeds = false
    @State private var perRow = 4
    /// How many "Needs you" cards fit in one row.
    @State private var cardsPerRow = 5

    static let rowLimit = 5
    nonisolated static let columnWidth: CGFloat = 230
    nonisolated static let cardWidth: CGFloat = 190
    /// Room kept at the row's end for "+N more".
    nonisolated static let moreWidth: CGFloat = 64

    var body: some View {
        let layout = model.tabOverview(of: project.id, query: query)
        let shown = layout.columns.map { column in
            expanded.contains(column.id) ? column.entries.count : min(column.entries.count, Self.rowLimit)
        }
        let needsShown = needsCount(layout)
        VStack(alignment: .leading, spacing: 0) {
            header(layout)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: DesignTokens.space12) {
                        if !layout.needs.isEmpty { needsYou(layout, shown: needsShown) }
                        columns(layout, shown: shown)
                        if layout.isEmpty {
                            Text(query.isEmpty ? "No tabs in this project." : "No tab matches “\(query)”.")
                                .font(DesignTokens.bodyFont)
                                .foregroundStyle(DesignTokens.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, DesignTokens.space16)
                        }
                    }
                    .padding(DesignTokens.space12)
                }
                .onChange(of: spot) { _, spot in
                    if let spot { proxy.scrollTo(Self.rowID(spot), anchor: nil) }
                }
            }
            hints
        }
        .background(DesignTokens.popupBackground)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.popupRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.popupRadius, style: .continuous)
                .strokeBorder(DesignTokens.popupBorder, lineWidth: DesignTokens.strokeHairline)
        )
        .onChange(of: query, initial: true) {
            spot = TabOverview.first(in: layout, shown: shown)
        }
        .onChange(of: layout) { old, new in
            spot = TabOverview.keep(spot, from: old, in: new, shown: shownCounts(new), needsShown: needsCount(new))
        }
        .onChange(of: model.selectedProjectID) { close() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tab Overview")
        .accessibilityIdentifier("tab-overview")
    }

    // MARK: Parts

    private func header(_ layout: TabOverview.Layout) -> some View {
        HStack(spacing: DesignTokens.space8) {
            Text(
                "Tab Overview · \(project.name) · \(Self.count(layout.tabCount, "tab")) in \(Self.count(layout.groupCount, "group"))"
            )
            .font(DesignTokens.bodyStrongFont)
            .foregroundStyle(DesignTokens.textPrimary)
            .lineLimit(1)
            .layoutPriority(1)
            OverviewSearchField(
                text: $query, placeholder: "Filter tabs, groups, worktrees",
                onMove: { direction in
                    let current = model.tabOverview(of: project.id, query: query)
                    spot = TabOverview.move(
                        spot, direction, in: current, shown: shownCounts(current),
                        needsShown: needsCount(current), perRow: perRow)
                },
                onOpen: { open(expandingGroup: false) },
                onShowGroup: { open(expandingGroup: true) },
                onCloseTab: closeHighlightedTab,
                onCancel: close
            )
            .frame(minWidth: 160, maxWidth: 300)
            .frame(height: DesignTokens.tabHeight)
            .accessibilityIdentifier("tab-overview-filter")
            Toggle("Needs you first", isOn: Bindable(model.shell).overviewNeedsFirst)
                .toggleStyle(.checkbox)
                .font(DesignTokens.secondaryFont)
                .fixedSize()
                .help("Waiting and finished tabs lead each group; off keeps the strip's order")
                .accessibilityIdentifier("tab-overview-needs-first")
            Spacer(minLength: 0)
            Button(action: close) {
                Image(systemName: "xmark")
                    .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.iconButtonSize)
            }
            .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
            .help("Close (Esc)")
            .accessibilityLabel("Close")
            .accessibilityIdentifier("tab-overview-close")
        }
        .padding(.horizontal, DesignTokens.space12)
        .padding(.vertical, DesignTokens.space8)
        .separatorBelow()
    }

    private func needsYou(_ layout: TabOverview.Layout, shown: Int) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.space6) {
            HStack(spacing: DesignTokens.space6) {
                Text("Needs you").font(DesignTokens.secondaryStrongFont).foregroundStyle(DesignTokens.textSecondary)
                Text(verbatim: "\(layout.needs.count)")
                    .font(DesignTokens.secondaryFont)
                    .monospacedDigit()
                    .foregroundStyle(DesignTokens.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            HStack(alignment: .center, spacing: DesignTokens.space8) {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: DesignTokens.space8, alignment: .leading),
                        count: showsAllNeeds ? cardsPerRow : max(1, min(cardsPerRow, shown))),
                    alignment: .leading, spacing: DesignTokens.space8
                ) {
                    ForEach(layout.needs.prefix(shown)) { entry in
                        if let item = model.session(entry.id) {
                            NeedsCard(
                                model: model, project: project.id, item: item,
                                isFocused: spot == TabOverview.Spot(column: nil, id: entry.id)
                            ) { activate(item) }
                            .id(Self.rowID(TabOverview.Spot(column: nil, id: entry.id)))
                        }
                    }
                }
                .frame(
                    maxWidth: showsAllNeeds || shown >= cardsPerRow
                        ? .infinity : CGFloat(shown) * (Self.cardWidth + DesignTokens.space8),
                    alignment: .leading)
                if layout.needs.count > shown {
                    MoreButton(count: layout.needs.count - shown) { showsAllNeeds = true }
                        .frame(width: Self.moreWidth, alignment: .leading)
                }
                Spacer(minLength: 0)
            }
            .onGeometryChange(for: Int.self) { proxy in
                max(1, Int((proxy.size.width - Self.moreWidth) / (Self.cardWidth + DesignTokens.space8)))
            } action: {
                cardsPerRow = $0
            }
        }
    }

    private func columns(_ layout: TabOverview.Layout, shown: [Int]) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: DesignTokens.space16, verticalSpacing: DesignTokens.space16) {
            let rows = stride(from: 0, to: layout.columns.count, by: perRow).map { start in
                Array(start..<min(start + perRow, layout.columns.count))
            }
            ForEach(rows, id: \.self) { indices in
                GridRow(alignment: .top) {
                    ForEach(indices, id: \.self) { index in
                        column(layout.columns[index], index: index, shown: shown[index])
                    }
                    ForEach(indices.count..<perRow, id: \.self) { _ in Color.clear.gridCellUnsizedAxes(.vertical) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: Int.self) { proxy in
            max(1, Int((proxy.size.width + DesignTokens.space16) / (Self.columnWidth + DesignTokens.space16)))
        } action: {
            perRow = $0
        }
    }

    private func column(_ column: TabOverview.Column, index: Int, shown: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ColumnHead(model: model, project: project.id, group: column.group, count: column.total)
            ForEach(column.entries.prefix(shown)) { entry in
                if let item = model.session(entry.id) {
                    let here = TabOverview.Spot(column: index, id: entry.id)
                    DenseRow(model: model, item: item, isFocused: spot == here) { activate(item) }
                        .id(Self.rowID(here))
                }
            }
            if column.entries.count > shown {
                MoreButton(count: column.entries.count - shown) { expanded.insert(column.id) }
                    .padding(.top, DesignTokens.space2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(column.group.map(Self.groupName) ?? "No group")
    }

    private var hints: some View {
        HStack(spacing: DesignTokens.space12) {
            ForEach(Self.keys, id: \.0) { key, action in
                HStack(spacing: DesignTokens.space4) {
                    Text(key).fontWeight(.semibold).foregroundStyle(DesignTokens.textPrimary)
                    Text(action)
                }
            }
            Spacer(minLength: 0)
        }
        .font(DesignTokens.secondaryFont)
        .foregroundStyle(DesignTokens.textSecondary)
        .lineLimit(1)
        .padding(.horizontal, DesignTokens.space12)
        .padding(.vertical, DesignTokens.space6)
        .overlay(alignment: .top) {
            Rectangle().fill(DesignTokens.separator).frame(height: DesignTokens.strokeHairline)
        }
        .accessibilityHidden(true)
    }

    static let keys = [
        ("↑↓←→", "move"), ("↩", "open the tab"), ("type", "filter"), ("⌘⌫", "close the tab…"),
        ("esc / ⇧⌘\\", "close"), ("⌥↩", "open the group in the strip"),
    ]

    // MARK: Actions

    private func shownCounts(_ layout: TabOverview.Layout) -> [Int] {
        layout.columns.map { expanded.contains($0.id) ? $0.entries.count : min($0.entries.count, Self.rowLimit) }
    }

    private func needsCount(_ layout: TabOverview.Layout) -> Int {
        // One row, then "+N more".
        showsAllNeeds ? layout.needs.count : min(layout.needs.count, cardsPerRow)
    }

    /// The highlighted tab, only while it is still a tab of this project:
    /// `model.session` also finds sessions already closed into History.
    private var highlightedItem: SessionItem? {
        guard let spot, let item = model.session(spot.id), item.hasTab, item.projectID == project.id else {
            return nil
        }
        return item
    }

    private func open(expandingGroup: Bool) {
        guard let item = highlightedItem else { return }
        if expandingGroup {
            model.showGroupExpanded(of: item)
            close()
        } else {
            activate(item)
        }
    }

    private func activate(_ item: SessionItem) {
        model.shell.isTabOverviewShown = false
        model.activate(item)
    }

    /// ⌘⌫: as the tab's close button (a live session asks first).
    private func closeHighlightedTab() {
        guard let item = highlightedItem else { return }
        model.closeSession(item)
    }

    private func close() {
        model.shell.isTabOverviewShown = false
    }

    static func rowID(_ spot: TabOverview.Spot) -> String {
        "\(spot.column.map(String.init) ?? "needs")-\(spot.id)"
    }

    static func count(_ count: Int, _ noun: String) -> String {
        "\(count) \(noun)\(count == 1 ? "" : "s")"
    }

    static func groupName(_ group: TabGroup) -> String {
        group.name.isEmpty ? "\(group.color.displayName) group" : group.name
    }
}

/// The state of a tab in a word or two, and whether it is the user's turn.
@MainActor
enum OverviewState {
    static func text(of item: SessionItem, model: AppModel) -> (text: String, needsYou: Bool) {
        if let attention = model.attentionItem(of: item) {
            switch attention.reason {
            case .inputRequired: return (item.agentShortDescription ?? "needs input", true)
            case .agentError: return ("failed", true)
            case .taskCompleted: return ("finished", false)
            case .attentionSignal: return ("asks for you", true)
            case .userMark: return ("marked", false)
            }
        }
        return (item.agentShortDescription ?? item.stateDescription, false)
    }

    private static let format = Date.FormatStyle(date: .omitted, time: .shortened)

    static func time(of item: SessionItem) -> String {
        item.lastActivity.date.formatted(format)
    }
}

/// A "Needs you" card: the dot, the agent, the title and the time; the
/// group's colour and name, and the reason.
private struct NeedsCard: View {
    let model: AppModel
    let project: ProjectID
    let item: SessionItem
    let isFocused: Bool
    let open: () -> Void

    var body: some View {
        let state = OverviewState.text(of: item, model: model)
        let group = model.tabGrouping(of: project).group(of: item.id)
        Button(action: open) {
            VStack(alignment: .leading, spacing: DesignTokens.space4) {
                HStack(spacing: DesignTokens.space6) {
                    StatusDot(indicator: item.indicator, isUnread: true)
                    AgentMark(provider: item.provider)
                    Text(item.title)
                        .font(DesignTokens.bodyStrongFont)
                        .foregroundStyle(DesignTokens.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: DesignTokens.space4)
                    Text(OverviewState.time(of: item)).monospacedDigit().foregroundStyle(DesignTokens.textMuted)
                }
                HStack(spacing: DesignTokens.space6) {
                    if let group {
                        GroupMark(color: group.color)
                        Text(TabOverviewSheet.groupName(group)).foregroundStyle(DesignTokens.textSecondary)
                    } else {
                        Text("No group").foregroundStyle(DesignTokens.textSecondary)
                    }
                    Text(state.text)
                        .fontWeight(state.needsYou ? .semibold : .regular)
                        .foregroundStyle(state.needsYou ? DesignTokens.statusWarning : DesignTokens.textSecondary)
                }
                .lineLimit(1)
            }
            .font(DesignTokens.secondaryFont)
            .padding(DesignTokens.space8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                DesignTokens.insetBackground,
                in: RoundedRectangle(cornerRadius: DesignTokens.controlRadius + DesignTokens.space2, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.controlRadius + DesignTokens.space2, style: .continuous)
                    .strokeBorder(
                        isFocused ? AnyShapeStyle(DesignTokens.accent) : AnyShapeStyle(DesignTokens.separator),
                        lineWidth: isFocused ? DesignTokens.strokeFocus : DesignTokens.strokeHairline)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityValue("\(group.map(TabOverviewSheet.groupName) ?? "No group"), \(state.text)")
        .accessibilityAddTraits(isFocused ? .isSelected : [])
        .accessibilityIdentifier("tab-overview-card")
    }
}

/// A tab in a group's column: dot, agent, title, state and time.
private struct DenseRow: View {
    let model: AppModel
    let item: SessionItem
    let isFocused: Bool
    let open: () -> Void
    @State private var isHovered = false

    var body: some View {
        let state = OverviewState.text(of: item, model: model)
        Button(action: open) {
            HStack(spacing: DesignTokens.space6) {
                StatusDot(indicator: item.indicator, isUnread: model.attentionItem(of: item) != nil)
                AgentMark(provider: item.provider)
                Text(item.title)
                    .font(DesignTokens.bodyFont)
                    .foregroundStyle(DesignTokens.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: DesignTokens.space4)
                Text(state.text)
                    .font(DesignTokens.secondaryFont)
                    .fontWeight(state.needsYou ? .semibold : .regular)
                    .foregroundStyle(state.needsYou ? DesignTokens.statusWarning : DesignTokens.textSecondary)
                    .lineLimit(1)
                    .layoutPriority(-1)
                Text(OverviewState.time(of: item))
                    .font(DesignTokens.secondaryFont)
                    .monospacedDigit()
                    .foregroundStyle(DesignTokens.textMuted)
                    .fixedSize()
            }
            .padding(.horizontal, DesignTokens.space4)
            .frame(height: DesignTokens.rowHeight - DesignTokens.space2)
            .background(
                RowBackground(isSelected: isFocused, isHovered: isHovered, isActive: true)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("\(item.title)\n\(item.provider.displayName) · \(item.statusLine)")
        .accessibilityLabel(item.title)
        .accessibilityValue("\(item.provider.displayName), \(state.text)")
        .accessibilityAddTraits(isFocused ? .isSelected : [])
        .accessibilityIdentifier("tab-overview-row")
    }
}

/// A column's head: the group's colour, name and count, and its ⋯ menu,
/// over a line of its colour.
private struct ColumnHead: View {
    let model: AppModel
    let project: ProjectID
    let group: TabGroup?
    let count: Int

    var body: some View {
        HStack(spacing: DesignTokens.space6) {
            if let group {
                GroupMark(color: group.color)
                Text(TabOverviewSheet.groupName(group)).font(DesignTokens.secondaryStrongFont)
            } else {
                Text("No group").font(DesignTokens.secondaryStrongFont)
            }
            Text(verbatim: "\(count)").font(DesignTokens.secondaryFont).monospacedDigit()
                .foregroundStyle(DesignTokens.textSecondary)
            Spacer(minLength: 0)
            if let group {
                IslandMenuButton {
                    MenuEntry.submenu("New Session in Group") {
                        for provider in SessionProvider.allCases {
                            MenuEntry.button(provider.displayName) {
                                model.shell.isTabOverviewShown = false
                                model.newSession(provider, inGroup: group.id, of: project)
                            }
                        }
                    }
                    MenuEntry.button(group.isCollapsed ? "Expand in Strip" : "Collapse in Strip") {
                        model.toggleTabGroup(group.id, in: project)
                    }
                    MenuEntry.divider
                    MenuEntry.button("Close Group…", isDestructive: true) {
                        model.shell.isTabOverviewShown = false
                        model.closeTabGroup(group.id, in: project)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.space16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HoverButtonStyle(radius: DesignTokens.controlRadius))
                .help("Group actions")
                .accessibilityLabel("Actions of \(TabOverviewSheet.groupName(group))")
            }
        }
        .foregroundStyle(DesignTokens.textPrimary)
        .padding(.bottom, DesignTokens.space4)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(group.map { AnyShapeStyle($0.color.token) } ?? AnyShapeStyle(DesignTokens.separator))
                .frame(height: DesignTokens.space2)
        }
        .padding(.bottom, DesignTokens.space4)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct GroupMark: View {
    let color: TabGroupColor

    var body: some View {
        RoundedRectangle(cornerRadius: DesignTokens.space2, style: .continuous)
            .fill(color.token)
            .frame(width: DesignTokens.space8, height: DesignTokens.space8)
            .accessibilityHidden(true)
    }
}

private struct MoreButton: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button("+\(count) more", action: action)
            .buttonStyle(.plain)
            .font(DesignTokens.secondaryFont)
            .foregroundStyle(DesignTokens.textLink)
            .padding(.horizontal, DesignTokens.space4)
            .accessibilityIdentifier("tab-overview-more")
    }
}

/// The filter field: it keeps the focus while the sheet is open. ↑↓ move,
/// and ←→ too while it is empty (with text they move the caret); Return,
/// ⌥Return, ⌘⌫ while empty, Esc.
struct OverviewSearchField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let onMove: (TabOverview.Direction) -> Void
    let onOpen: () -> Void
    let onShowGroup: () -> Void
    let onCloseTab: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = placeholder
        field.delegate = context.coordinator
        field.sendsSearchStringImmediately = true
        field.setAccessibilityIdentifier("tab-overview-filter")
        DispatchQueue.main.async {
            guard let window = field.window else { return }
            context.coordinator.previous = window.firstResponder
            window.makeFirstResponder(field)
        }
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
    }

    /// Closing without a choice: the focus goes back where it was. A choice
    /// has focused its terminal already, and keeps that.
    static func dismantleNSView(_ field: NSSearchField, coordinator: Coordinator) {
        guard let window = field.window, let editor = field.currentEditor(), window.firstResponder === editor,
            let previous = coordinator.previous
        else { return }
        window.makeFirstResponder(previous)
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: OverviewSearchField
        weak var previous: NSResponder?

        init(_ parent: OverviewSearchField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            let isEmpty = textView.string.isEmpty
            switch selector {
            case #selector(NSResponder.moveDown(_:)): parent.onMove(.down)
            case #selector(NSResponder.moveUp(_:)): parent.onMove(.up)
            case #selector(NSResponder.moveLeft(_:)) where isEmpty: parent.onMove(.left)
            case #selector(NSResponder.moveRight(_:)) where isEmpty: parent.onMove(.right)
            case #selector(NSResponder.insertNewline(_:)): parent.onOpen()
            case #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)): parent.onShowGroup()
            case #selector(NSResponder.deleteToBeginningOfLine(_:)) where isEmpty: parent.onCloseTab()
            case #selector(NSResponder.cancelOperation(_:)): parent.onCancel()
            default: return false
            }
            return true
        }
    }
}

/// The sheet over the terminal while shown, the terminal dimmed; a click
/// on the dimmed part closes it. Its own view, so showing and hiding the
/// sheet updates only this, not the workspace around it.
struct TabOverviewLayer: View {
    let model: AppModel
    let project: Project

    var body: some View {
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

/// The strip's Tab Overview button, before All N: the 2×2 grid, pressed
/// while the overview is open; in every project, so its place never moves.
struct TabOverviewButton: View {
    let model: AppModel

    var body: some View {
        Button {
            model.toggleTabOverview()
        } label: {
            Image(systemName: "square.grid.2x2")
                .frame(width: DesignTokens.iconButtonSize, height: DesignTokens.tabHeight)
        }
        .buttonStyle(HoverButtonStyle(isOn: model.shell.isTabOverviewShown))
        .help("Tab Overview ⇧⌘\\")
        .accessibilityLabel("Tab Overview")
        .accessibilityAddTraits(model.shell.isTabOverviewShown ? .isSelected : [])
        .accessibilityIdentifier("tab-overview-button")
    }
}
