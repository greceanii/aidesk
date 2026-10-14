/// Moving between the tabs of one project (`UX.md`, "Hotkeys" and "Session
/// tabs"). Tabs are given in row order; the functions only choose, they
/// never start, stop or hide anything.
public enum TabNavigation {
    /// The tab after (`forward`) or before `current`, wrapping around the
    /// row. With no current tab: the first or the last. Nil without tabs.
    public static func neighbour(of current: SessionID?, in tabs: [SessionID], forward: Bool) -> SessionID? {
        guard !tabs.isEmpty else { return nil }
        guard let current, let index = tabs.firstIndex(of: current) else {
            return forward ? tabs.first : tabs.last
        }
        let next = (index + (forward ? 1 : -1) + tabs.count) % tabs.count
        return tabs[next]
    }

    /// The tab for Cmd+1 … Cmd+9: `number` counts from 1. Nil when the row
    /// is shorter.
    public static func tab(number: Int, in tabs: [SessionID]) -> SessionID? {
        guard number >= 1, number <= tabs.count else { return nil }
        return tabs[number - 1]
    }

    /// The tab that becomes active when `closing` leaves the row: the one to
    /// its right, else the one to its left; nil when it was the only tab or is
    /// not in the row.
    public static func successor(closing: SessionID, in tabs: [SessionID]) -> SessionID? {
        guard let index = tabs.firstIndex(of: closing), tabs.count > 1 else { return nil }
        return index + 1 < tabs.count ? tabs[index + 1] : tabs[index - 1]
    }
}
