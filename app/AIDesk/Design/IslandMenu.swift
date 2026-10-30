import AppKit
import SwiftUI

/// A row of a menu (phase 11, the user's request of 2026-10-28: every menu
/// in the Islands look, the dialogs native). A menu is written once as
/// these rows: `IslandMenuView` draws it as an Islands popup (a right click,
/// a ⋯ button), `NativeMenuContent` as a native menu where macOS needs one
/// (the menu bar).
struct MenuEntry {
    enum Kind {
        case action(() -> Void)
        case submenu([MenuEntry])
        case divider
        /// A section's title.
        case header
        /// A line that cannot be chosen ("No other session").
        case note
    }

    var title: String
    var kind: Kind
    var isEnabled = true
    /// A checkmark row: checked or not; nil for a plain one.
    var isChecked: Bool?
    var isDestructive = false
    var shortcut: KeyboardShortcut?
    /// A value on the right, muted, cut at its start when long (a path to copy).
    var detail: String?
    /// A repository's colour square before the title.
    var square: Int?
    var identifier: String?

    static func button(
        _ title: String, shortcut: KeyboardShortcut? = nil, detail: String? = nil, isEnabled: Bool = true,
        isDestructive: Bool = false, identifier: String? = nil, action: @escaping () -> Void
    ) -> MenuEntry {
        MenuEntry(
            title: title, kind: .action(action), isEnabled: isEnabled, isDestructive: isDestructive,
            shortcut: shortcut, detail: detail, identifier: identifier)
    }

    static func toggle(
        _ title: String, isOn: Bool, isEnabled: Bool = true, square: Int? = nil, action: @escaping () -> Void
    ) -> MenuEntry {
        MenuEntry(title: title, kind: .action(action), isEnabled: isEnabled, isChecked: isOn, square: square)
    }

    static func submenu(_ title: String, isEnabled: Bool = true, @MenuBuilder _ content: () -> [MenuEntry])
        -> MenuEntry
    {
        let entries = content()
        return MenuEntry(title: title, kind: .submenu(entries), isEnabled: isEnabled && !entries.isEmpty)
    }

    static var divider: MenuEntry { MenuEntry(title: "", kind: .divider) }
    static func header(_ title: String) -> MenuEntry { MenuEntry(title: title, kind: .header) }
    static func note(_ title: String) -> MenuEntry { MenuEntry(title: title, kind: .note, isEnabled: false) }

    /// A row the keyboard and the pointer can choose.
    var isChoosable: Bool {
        switch kind {
        case .action, .submenu: isEnabled
        default: false
        }
    }

    /// Without dividers at the ends or two in a row (rows left out by a condition).
    static func tidy(_ entries: [MenuEntry]) -> [MenuEntry] {
        var result: [MenuEntry] = []
        for entry in entries {
            if case .divider = entry.kind {
                guard let last = result.last, !last.isDivider else { continue }
            }
            result.append(entry)
        }
        while result.last?.isDivider == true { result.removeLast() }
        return result
    }

    var isDivider: Bool {
        if case .divider = kind { return true }
        return false
    }

    /// "⇧⌘C", "⌘⌫".
    static func text(of shortcut: KeyboardShortcut) -> String {
        var text = ""
        let modifiers = shortcut.modifiers
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        switch shortcut.key {
        case .delete: text += "⌫"
        case .return: text += "↩"
        case .escape: text += "⎋"
        case .tab: text += "⇥"
        case .space: text += "Space"
        default: text += String(shortcut.key.character).uppercased()
        }
        return text
    }
}

@resultBuilder
enum MenuBuilder {
    static func buildExpression(_ entry: MenuEntry) -> [MenuEntry] { [entry] }
    static func buildExpression(_ entries: [MenuEntry]) -> [MenuEntry] { entries }
    static func buildBlock(_ parts: [MenuEntry]...) -> [MenuEntry] { parts.flatMap { $0 } }
    static func buildOptional(_ entries: [MenuEntry]?) -> [MenuEntry] { entries ?? [] }
    static func buildEither(first entries: [MenuEntry]) -> [MenuEntry] { entries }
    static func buildEither(second entries: [MenuEntry]) -> [MenuEntry] { entries }
    static func buildArray(_ parts: [[MenuEntry]]) -> [MenuEntry] { parts.flatMap { $0 } }
}

/// The rows as a native menu's content: the menu bar's Session and Project
/// menus show what the Islands menus show.
struct NativeMenuContent: View {
    let entries: [MenuEntry]

    var body: some View {
        let entries = MenuEntry.tidy(entries)
        ForEach(entries.indices, id: \.self) { index in
            row(entries[index])
        }
    }

    @ViewBuilder private func row(_ entry: MenuEntry) -> some View {
        switch entry.kind {
        case .action(let action):
            if let isChecked = entry.isChecked {
                Toggle(entry.title, isOn: Binding(get: { isChecked }, set: { _ in action() }))
                    .disabled(!entry.isEnabled)
            } else {
                Button(entry.title, role: entry.isDestructive ? .destructive : nil, action: action)
                    .keyboardShortcut(entry.shortcut)
                    .disabled(!entry.isEnabled)
            }
        case .submenu(let children):
            Menu(entry.title) { NativeMenuContent(entries: children) }
                .disabled(!entry.isEnabled)
        case .divider:
            Divider()
        case .header, .note:
            Text(entry.title)
        }
    }
}

/// A menu shown at the pointer by a right click (`islandContextMenu`).
struct IslandMenuRequest: Equatable {
    let id = UUID()
    let entries: [MenuEntry]
    /// Where the pointer was, on the screen.
    let point: CGPoint

    static func == (lhs: IslandMenuRequest, rhs: IslandMenuRequest) -> Bool { lhs.id == rhs.id }
}

extension View {
    /// A right click (or a Control-click) shows `entries` in an Islands
    /// menu at the pointer, instead of a native context menu. The rows are
    /// made at the click, so they say what is true then.
    func islandContextMenu(model: AppModel, @MenuBuilder _ entries: @escaping () -> [MenuEntry]) -> some View {
        onSecondaryClick { point in
            model.closeBranchPopups()
            model.shell.islandMenu = IslandMenuRequest(entries: entries(), point: point)
        }
        .accessibilityAction(named: "Show Menu") {
            model.closeBranchPopups()
            model.shell.islandMenu = IslandMenuRequest(entries: entries(), point: NSEvent.mouseLocation)
        }
    }

    /// Where the right-click menus of the window open (one at a time).
    func islandMenuHost(model: AppModel) -> some View {
        islandPopup(
            isPresented: model.shell.islandMenu != nil, edge: .bottom, alignsLeading: true, drawsChrome: false,
            at: model.shell.islandMenu?.point, contentID: model.shell.islandMenu?.id,
            onClose: { model.shell.islandMenu = nil },
            content: {
                if let request = model.shell.islandMenu {
                    IslandMenuView(entries: request.entries) { model.shell.islandMenu = nil }
                }
            })
    }
}

/// A button that opens `entries` in an Islands menu below it: the ⋯ menus
/// and "+ Session".
struct IslandMenuButton<Label: View>: View {
    var alignsLeading = false
    let entries: () -> [MenuEntry]
    @ViewBuilder let label: () -> Label
    @State private var shown: [MenuEntry]?
    /// A click on the button while its menu is open closes the menu (the
    /// click outside it) and must not open it again.
    @State private var closedAt = Date.distantPast

    init(
        alignsLeading: Bool = false, @MenuBuilder entries: @escaping () -> [MenuEntry],
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.alignsLeading = alignsLeading
        self.entries = entries
        self.label = label
    }

    var body: some View {
        Button {
            guard Date().timeIntervalSince(closedAt) > 0.3 else { return }
            shown = entries()
        } label: {
            label()
        }
        .islandPopup(
            isPresented: shown != nil, edge: .bottom, alignsLeading: alignsLeading, drawsChrome: false,
            onClose: close,
            content: { IslandMenuView(entries: shown ?? [], close: close) })
    }

    private func close() {
        shown = nil
        closedAt = Date()
    }
}

/// An Islands menu: its rows in a box, a submenu in a box beside its row
/// (opened by the pointer, a click or →). ↑ ↓ move, → ← open and close a
/// submenu, Return or Space chooses, Escape closes.
struct IslandMenuView: View {
    let entries: [MenuEntry]
    let close: () -> Void
    /// The submenu opened at each level: its row's index.
    @State private var path: [Int] = []
    @State private var highlighted: Position?
    @State private var rowTops: [Position: CGFloat] = [:]
    @State private var boxHeights: [Int: CGFloat] = [:]
    /// Near the screen's right edge the submenus open to the left of their
    /// rows, as a native menu's; the menu itself stays under the pointer.
    @State private var cascadesLeft = false
    /// From the menu's top to the screen's bottom: a submenu is lifted to fit.
    @State private var roomBelow = CGFloat.infinity
    @FocusState private var isFocused: Bool

    /// `opening`: the submenus open from the start (the window pictures).
    init(entries: [MenuEntry], opening: [Int] = [], close: @escaping () -> Void) {
        self.entries = entries
        self.close = close
        _path = State(initialValue: opening)
    }

    struct Position: Hashable {
        let level: Int
        let index: Int
    }

    private static let space = "island-menu"

    var body: some View {
        let levels = self.levels
        let order = cascadesLeft ? Array(levels.indices.reversed()) : Array(levels.indices)
        HStack(alignment: .top, spacing: DesignTokens.space2) {
            ForEach(order, id: \.self) { level in
                box(levels[level], level: level)
                    .background {
                        GeometryReader { geometry in
                            Color.clear.preference(key: MenuBoxHeights.self, value: [level: geometry.size.height])
                        }
                    }
                    .padding(.top, top(of: level))
            }
        }
        .fixedSize()
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(MenuRowTops.self) { rowTops = $0 }
        .onPreferenceChange(MenuBoxHeights.self) { boxHeights = $0 }
        .background(
            MenuPanelProbe { left, room in
                cascadesLeft = left
                roomBelow = room
            }
        )
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear { isFocused = true }
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .return, .space]) { press in
            key(press.key)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("island-menu")
    }

    /// A submenu's box beside its row, lifted when it would pass the screen's bottom.
    private func top(of level: Int) -> CGFloat {
        guard level > 0, path.count >= level else { return 0 }
        let wanted = (rowTops[Position(level: level - 1, index: path[level - 1])] ?? 0) - DesignTokens.space4
        let fitting = roomBelow - (boxHeights[level] ?? 0) - DesignTokens.space4
        return max(0, min(wanted, fitting))
    }

    /// The rows of each open level: the menu, then each opened submenu.
    private var levels: [[MenuEntry]] {
        var result = [MenuEntry.tidy(entries)]
        for index in path {
            guard let last = result.last, last.indices.contains(index), case .submenu(let children) = last[index].kind
            else { break }
            result.append(MenuEntry.tidy(children))
        }
        return result
    }

    private func box(_ rows: [MenuEntry], level: Int) -> some View {
        let hasChecks = rows.contains { $0.isChecked != nil }
        let list = VStack(alignment: .leading, spacing: 0) {
            ForEach(rows.indices, id: \.self) { index in
                row(rows[index], at: Position(level: level, index: index), hasChecks: hasChecks)
            }
        }
        .padding(.vertical, DesignTokens.space4)
        // As wide as its widest row, never narrower: no title or shortcut is cut.
        .frame(minWidth: 200, alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
        return IslandPopupChrome {
            if rows.count > 24 {
                ScrollView { list }.frame(height: 520)
            } else {
                list
            }
        }
    }

    @ViewBuilder private func row(_ entry: MenuEntry, at position: Position, hasChecks: Bool) -> some View {
        switch entry.kind {
        case .divider:
            Rectangle().fill(DesignTokens.separator).frame(height: DesignTokens.strokeHairline)
                .padding(.vertical, DesignTokens.space4)
        case .header:
            Text(entry.title)
                .font(DesignTokens.secondaryStrongFont)
                .foregroundStyle(DesignTokens.textSecondary)
                .lineLimit(1)
                .padding(.horizontal, DesignTokens.space12)
                .frame(height: DesignTokens.rowHeight)
        case .note:
            Text(entry.title)
                .font(DesignTokens.secondaryFont)
                .foregroundStyle(DesignTokens.textSecondary)
                .lineLimit(1)
                .padding(.horizontal, DesignTokens.space12)
                .frame(height: DesignTokens.rowHeight)
        case .action, .submenu:
            MenuRow(
                entry: entry, hasChecks: hasChecks, isHighlighted: highlighted == position,
                isOpen: path.count > position.level && path[position.level] == position.index
            ) { isHovered in
                guard isHovered, entry.isEnabled else { return }
                highlight(position)
            } choose: {
                choose(position)
            }
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(
                        key: MenuRowTops.self, value: [position: geometry.frame(in: .named(Self.space)).minY])
                }
            }
        }
    }

    // MARK: Choosing

    /// The pointer or the keyboard is on a row: its submenu opens, a deeper one closes.
    private func highlight(_ position: Position) {
        highlighted = position
        var opened = Array(path.prefix(position.level))
        if case .submenu = row(at: position)?.kind { opened.append(position.index) }
        if opened != path { path = opened }
    }

    private func choose(_ position: Position) {
        guard let entry = row(at: position), entry.isEnabled else { return }
        switch entry.kind {
        case .action(let action):
            close()
            action()
        case .submenu:
            highlight(position)
            if let first = firstChoosable(level: position.level + 1) {
                highlighted = Position(level: position.level + 1, index: first)
            }
        default:
            break
        }
    }

    private func row(at position: Position) -> MenuEntry? {
        let levels = self.levels
        guard levels.indices.contains(position.level), levels[position.level].indices.contains(position.index)
        else { return nil }
        return levels[position.level][position.index]
    }

    private func firstChoosable(level: Int) -> Int? {
        let levels = self.levels
        guard levels.indices.contains(level) else { return nil }
        return levels[level].firstIndex(where: \.isChoosable)
    }

    private func key(_ key: KeyEquivalent) -> KeyPress.Result {
        let levels = self.levels
        let level = highlighted?.level ?? 0
        let rows = levels[min(level, levels.count - 1)]
        switch key {
        case .downArrow, .upArrow:
            let choosable = rows.indices.filter { rows[$0].isChoosable }
            guard !choosable.isEmpty else { return .handled }
            let next: Int
            if let current = highlighted?.index, let at = choosable.firstIndex(of: current) {
                next = choosable[(at + (key == .downArrow ? 1 : choosable.count - 1)) % choosable.count]
            } else {
                next = key == .downArrow ? choosable[0] : choosable[choosable.count - 1]
            }
            highlight(Position(level: level, index: next))
        case .rightArrow:
            if let highlighted, case .submenu = row(at: highlighted)?.kind { choose(highlighted) }
        case .leftArrow:
            // The submenu closes; its row is the one chosen again.
            if level > 0, path.count >= level {
                highlighted = Position(level: level - 1, index: path[level - 1])
                path = Array(path.prefix(level - 1))
            }
        case .return, .space:
            if let highlighted { choose(highlighted) }
        default:
            return .ignored
        }
        return .handled
    }
}

private struct MenuRow: View {
    let entry: MenuEntry
    let hasChecks: Bool
    let isHighlighted: Bool
    let isOpen: Bool
    let hover: (Bool) -> Void
    let choose: () -> Void
    /// A long detail (an absolute path) is cut here, not the menu made wider.
    static let detailWidth: CGFloat = 320
    /// The title of a row with a detail ("Path from Repository Root").
    static let titleWidth: CGFloat = 180

    var body: some View {
        let isSubmenu: Bool = {
            if case .submenu = entry.kind { return true }
            return false
        }()
        HStack(spacing: DesignTokens.space6) {
            if hasChecks {
                Image(systemName: "checkmark")
                    .font(DesignTokens.disclosureFont)
                    .opacity(entry.isChecked == true ? 1 : 0)
                    .frame(width: DesignTokens.space10)
            }
            if let square = entry.square {
                RepositorySquare(index: square)
            }
            Text(entry.title)
                .foregroundStyle(
                    !entry.isEnabled
                        ? DesignTokens.textDisabled
                        : entry.isDestructive ? DesignTokens.textError : DesignTokens.textPrimary
                )
                .lineLimit(1)
                .truncationMode(.middle)
                // The values of a box start in one column.
                .frame(width: entry.detail == nil ? nil : MenuRow.titleWidth, alignment: .leading)
            if let detail = entry.detail {
                Text(detail)
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .frame(maxWidth: MenuRow.detailWidth, alignment: .leading)
            }
            Spacer(minLength: DesignTokens.space20)
            if let shortcut = entry.shortcut {
                Text(MenuEntry.text(of: shortcut))
                    .font(DesignTokens.secondaryFont)
                    .foregroundStyle(DesignTokens.textSecondary)
            }
            if isSubmenu {
                Image(systemName: "chevron.right")
                    .font(DesignTokens.disclosureFont)
                    .foregroundStyle(DesignTokens.textMuted)
            }
        }
        .padding(.horizontal, DesignTokens.space8)
        .frame(height: DesignTokens.rowHeight)
        .background(RowBackground(isSelected: isHighlighted || isOpen, isHovered: false))
        .padding(.horizontal, DesignTokens.space4)
        .contentShape(Rectangle())
        .onHover(perform: hover)
        .onTapGesture(perform: choose)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(entry.title)
        .accessibilityValue(
            entry.isChecked == true ? "checked" : entry.detail ?? entry.shortcut.map(MenuEntry.text(of:)) ?? ""
        )
        .accessibilityAction(.default, choose)
        .modifier(OptionalIdentifier(identifier: entry.identifier))
        .disabled(!entry.isEnabled)
    }
}

private struct OptionalIdentifier: ViewModifier {
    let identifier: String?

    func body(content: Content) -> some View {
        if let identifier { content.accessibilityIdentifier(identifier) } else { content }
    }
}

/// The tops of a menu's rows, for the submenu boxes beside them.
private struct MenuRowTops: PreferenceKey {
    static let defaultValue: [IslandMenuView.Position: CGFloat] = [:]
    static func reduce(
        value: inout [IslandMenuView.Position: CGFloat], nextValue: () -> [IslandMenuView.Position: CGFloat]
    ) {
        value.merge(nextValue()) { $1 }
    }
}

/// The heights of a menu's boxes, by level.
private struct MenuBoxHeights: PreferenceKey {
    static let defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Tells the menu where its panel is on the screen once the presenter has
/// placed it, and has the panel keep the menu's corner while submenus
/// open: its top-left, or its top-right when they open to the left.
private struct MenuPanelProbe: NSViewRepresentable {
    let report: (_ cascadesLeft: Bool, _ roomBelow: CGFloat) -> Void

    func makeNSView(context: Context) -> MenuPanelProbeView {
        let view = MenuPanelProbeView()
        view.report = report
        return view
    }

    func updateNSView(_ view: MenuPanelProbeView, context: Context) {}
}

final class MenuPanelProbeView: NSView {
    var report: ((Bool, CGFloat) -> Void)?
    /// A submenu's box needs about this much beside the menu.
    static let submenuRoom: CGFloat = 280

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        // After the presenter has put the panel at its place.
        Task { @MainActor [weak self] in self?.measure() }
    }

    func measure() {
        guard let panel = window as? IslandPopupPanel, let screen = panel.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        let left = visible.maxX - panel.frame.maxX < Self.submenuRoom
        panel.keepCorner(growingLeading: left)
        report?(left, panel.frame.maxY - visible.minY)
    }
}
