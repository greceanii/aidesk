import AIDeskCore
import AppKit
import Foundation
import Testing

@testable import AIDesk

/// The Islands layout (14.6): the widths of the islands and the gaps
/// between them, dragging a gap, hidden islands.
struct IslandLayoutTests {
    private let gap = DesignTokens.islandGap

    /// The islands and their gaps (to each other and to the window edges)
    /// fill the window exactly: nothing overlaps, nothing is left over.
    private func total(_ layout: IslandLayout) -> CGFloat {
        let islands = [layout.sidebar, layout.sidePanel].compactMap { $0 } + [layout.workspace]
        return islands.reduce(0, +) + gap * CGFloat(islands.count + 1)
    }

    @Test func theMinimumWindowFitsEveryIslandAtItsMinimum() {
        let layout = IslandLayout(width: 1000, sidebar: 360, sidePanel: 420)
        #expect(total(layout) == 1000)
        #expect(layout.workspace == IslandLayout.workspaceMinimum)
        // The side panel gives way first, down to its minimum, then the sidebar.
        #expect(layout.sidePanel == IslandLayout.sidePanelRange.lowerBound)
        #expect(layout.sidebar == 1000 - gap * 4 - IslandLayout.workspaceMinimum - 220)
        // The default widths with the 6 pt gaps of phase 15 need 1004 pt: the side panel gives 4 pt.
        let defaults = IslandLayout(
            width: 1000, sidebar: DesignTokens.sidebarWidth, sidePanel: DesignTokens.sidePanelWidth)
        #expect(defaults.sidebar == 240 && defaults.sidePanel == 256 && defaults.workspace == 480)
    }

    @Test func aWideWindowKeepsTheChosenWidths() {
        let layout = IslandLayout(width: 1600, sidebar: 300, sidePanel: 400)
        #expect(layout.sidebar == 300)
        #expect(layout.sidePanel == 400)
        #expect(total(layout) == 1600)
        // Out of range values are brought into the range.
        let clamped = IslandLayout(width: 1600, sidebar: 50, sidePanel: 900)
        #expect(clamped.sidebar == IslandLayout.sidebarRange.lowerBound)
        #expect(clamped.sidePanel == IslandLayout.sidePanelRange.upperBound)
    }

    @Test func hiddenIslandsLeaveNoGap() {
        let none = IslandLayout(width: 1200, sidebar: nil, sidePanel: nil)
        #expect(none.workspace == 1200 - gap * 2)
        let sidebarOnly = IslandLayout(width: 1200, sidebar: 240, sidePanel: nil)
        #expect(sidebarOnly.sidePanel == nil)
        #expect(sidebarOnly.workspace == 1200 - 240 - gap * 3)
        #expect(total(sidebarOnly) == 1200)
    }

    @Test func draggingAGapResizesItsNeighbours() {
        let layout = IslandLayout(width: 1280, sidebar: 240, sidePanel: 260)
        // To the right widens the sidebar, within its range.
        #expect(layout.sidebarWidth(from: 240, by: 60) == 300)
        #expect(layout.sidebarWidth(from: 240, by: 500) == IslandLayout.sidebarRange.upperBound)
        #expect(layout.sidebarWidth(from: 240, by: -100) == IslandLayout.sidebarRange.lowerBound)
        // To the left widens the side panel.
        #expect(layout.sidePanelWidth(from: 260, by: -40) == 300)
        #expect(layout.sidePanelWidth(from: 260, by: 100) == IslandLayout.sidePanelRange.lowerBound)
        // The workspace keeps its minimum: a narrow window limits the drag.
        let narrow = IslandLayout(width: 1000, sidebar: 240, sidePanel: 260)
        #expect(narrow.sidebarWidth(from: 240, by: 100) == 240)
        let widened = IslandLayout(width: 1000, sidebar: narrow.sidebarWidth(from: 240, by: 100), sidePanel: 260)
        #expect(widened.workspace == IslandLayout.workspaceMinimum)
    }

    @Test func theSplitKeepsBothPanesUsable() {
        let width: CGFloat = 700
        let half = IslandLayout.splitPanes(width: width, fraction: 0.5)
        #expect(half.left + half.right + gap == width)
        #expect(half.left == half.right)
        let squeezed = IslandLayout.splitPanes(width: width, fraction: 0.05)
        #expect(squeezed.left == IslandLayout.paneMinimum)
        #expect(squeezed.right >= IslandLayout.paneMinimum)
        // Dragging the split's gap moves the boundary by the distance dragged.
        let moved = IslandLayout.splitFraction(width: width, from: 0.5, by: 50)
        let panes = IslandLayout.splitPanes(width: width, fraction: moved)
        #expect(abs(panes.left - (half.left + 50)) < 0.001)
        #expect(
            IslandLayout.splitFraction(width: width, from: 0.5, by: -1000) * (width - gap) == IslandLayout.paneMinimum)
    }
}

/// System / Light / Dark (14.4): the choice is kept, a launch argument wins
/// for one launch, and the menu has the three items.
@MainActor
@Suite(.serialized)
struct AppearanceSettingTests {
    private func store() throws -> (FilePreferenceStore, URL) {
        let directory = try FixturePaths.makeTemporaryDirectory(named: "preferences")
        let url = directory.appending(path: "preferences.plist")
        return (FilePreferenceStore(url: url), url)
    }

    @Test func theChoiceIsKeptAndRead() throws {
        defer { NSApp.appearance = nil }
        let (preferences, url) = try store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let setting = AppearanceSetting(store: preferences)
        #expect(setting.mode == .system)
        setting.select(.dark)
        #expect(NSApp.appearance?.name == .darkAqua)
        #expect(setting.isDark)
        setting.select(.light)
        #expect(NSApp.appearance?.name == .aqua)
        #expect(!setting.isDark)
        // A new launch reads the file.
        #expect(AppearanceSetting(store: FilePreferenceStore(url: url)).mode == .light)
        setting.select(.system)
        #expect(NSApp.appearance == nil)
        #expect(AppearanceSetting(store: FilePreferenceStore(url: url)).mode == .system)
    }

    @Test func aLaunchArgumentWinsAndIsNotStored() throws {
        defer { NSApp.appearance = nil }
        let (preferences, url) = try store()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        preferences.setString("light", forKey: AppearanceSetting.preferenceKey)
        let forced = AppearanceSetting(store: preferences, forced: .dark)
        #expect(forced.mode == .dark)
        forced.select(.system)
        #expect(FilePreferenceStore(url: url).string(forKey: AppearanceSetting.preferenceKey) == "light")
        #expect(
            LaunchOptions(arguments: ["AIDesk", "--appearance", "dark"], environment: [:]).appearance == .dark)
        #expect(LaunchOptions(arguments: ["AIDesk", "--appearance", "sepia"], environment: [:]).appearance == nil)
    }

    @Test func everyThemeChangeReachesTheTerminals() {
        defer { NSApp.appearance = nil }
        var changes: [Bool] = []
        let setting = AppearanceSetting(store: nil)
        setting.onThemeChange = { changes.append($0) }
        setting.select(.dark)
        setting.select(.dark)
        setting.select(.light)
        // The first choice reports dark unless macOS already was dark.
        #expect(changes.suffix(2) == [true, false] || changes == [false])
        #expect(changes.last == false)
    }

    /// View → Appearance: System, Light and Dark, the current one checked.
    @Test func theViewMenuHasTheAppearanceItems() throws {
        let view = try #require(NSApp.mainMenu?.items.first { $0.title == "View" }?.submenu)
        let appearance = try #require(view.items.first { $0.title == "Appearance" }?.submenu)
        let titles = appearance.items.map(\.title)
        #expect(titles == ["System", "Light", "Dark"])
        #expect(appearance.items.filter { $0.state == .on }.count == 1)
    }

    /// The left column (phase 15): the Attention island keeps its height
    /// within its range and leaves the projects island its minimum.
    @Test func theLeftColumnSharesItsHeight() {
        let tall = IslandLayout.leftColumnHeights(height: 800, attention: DesignTokens.attentionIslandHeight)
        #expect(tall.attention == 200 && tall.projects + tall.attention + DesignTokens.islandGap == 800)
        let short = IslandLayout.leftColumnHeights(height: 300, attention: 500)
        #expect(short.projects == IslandLayout.projectsMinimum)
        #expect(IslandLayout.leftColumnHeights(height: 800, attention: 10).attention == IslandLayout.attentionMinimum)
        // Dragging the gap down by 50 makes the Attention island 50 shorter.
        #expect(IslandLayout.attentionHeight(height: 800, from: 200, by: 50) == 150)
    }

    /// Hidden projects and worktrees are kept for the next launch (phase 15, gate 3).
    @Test func hiddenProjectsAndWorktreesAreKept() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "aidesk-hidden-\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: url) }
        let project = ProjectID(UUID())
        let visibility = SidebarVisibility(store: FilePreferenceStore(url: url))
        visibility.setHidden(project, true)
        visibility.setHidden(worktree: "/work/shop.worktrees/old", in: project, true)
        let again = SidebarVisibility(store: FilePreferenceStore(url: url))
        #expect(again.isHidden(project))
        #expect(again.isHidden(worktree: "/work/shop.worktrees/old", in: project))
        again.setHidden(project, false)
        again.setHidden(worktree: "/work/shop.worktrees/old", in: project, false)
        let third = SidebarVisibility(store: FilePreferenceStore(url: url))
        #expect(!third.isHidden(project) && third.hiddenWorktrees.isEmpty)
    }
}
