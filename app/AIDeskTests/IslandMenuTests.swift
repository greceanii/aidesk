import AppKit
import Foundation
import Observation
import SwiftUI
import Testing

@testable import AIDesk

/// The rows of the Islands menus (phase 11, the user, 2026-10-28): written
/// once, conditions leave no stray dividers, shortcuts read as the IDE's.
@MainActor
struct IslandMenuTests {
    @MenuBuilder private func menu(hasItem: Bool, groups: [String]) -> [MenuEntry] {
        MenuEntry.divider
        if hasItem {
            MenuEntry.button("Rename…") {}
        } else {
            MenuEntry.note("Nothing chosen")
        }
        MenuEntry.divider
        MenuEntry.divider
        MenuEntry.submenu("Move to Group") {
            for group in groups { MenuEntry.button(group) {} }
        }
        MenuEntry.button("Delete…", isDestructive: true) {}
        MenuEntry.divider
    }

    @Test func conditionsAndLoopsBuildTheRowsAndDividersAreTidied() {
        let rows = MenuEntry.tidy(menu(hasItem: true, groups: ["Work", "Home"]))
        #expect(rows.map(\.title) == ["Rename…", "", "Move to Group", "Delete…"])
        #expect(rows[1].isDivider && rows[3].isDestructive)
        guard case .submenu(let groups) = rows[2].kind else {
            Issue.record("no submenu")
            return
        }
        #expect(groups.map(\.title) == ["Work", "Home"])
        // An empty submenu cannot be opened; a note cannot be chosen.
        let empty = MenuEntry.tidy(menu(hasItem: false, groups: []))
        #expect(!empty[0].isChoosable && !empty[2].isChoosable)
        #expect(empty[3].isChoosable)
    }

    @Test func shortcutsReadAsTheIDEs() {
        #expect(MenuEntry.text(of: KeyboardShortcut("c", modifiers: [.command, .shift])) == "⇧⌘C")
        #expect(MenuEntry.text(of: KeyboardShortcut(.delete, modifiers: .command)) == "⌘⌫")
        #expect(MenuEntry.text(of: KeyboardShortcut("b", modifiers: [.command, .option])) == "⌥⌘B")
    }

    @Test func aChosenRowRunsItsActionOnce() {
        var runs = 0
        let row = MenuEntry.button("Copy Path") { runs += 1 }
        if case .action(let action) = row.kind { action() }
        #expect(runs == 1)
        let toggle = MenuEntry.toggle("Directory", isOn: true) {}
        #expect(toggle.isChecked == true && toggle.isChoosable)
    }
}

/// Where a menu's panel goes (the user's look, 2026-10-28: a submenu went
/// past the screen's right edge): near that edge the submenus open to the
/// left, and a growing menu keeps its top corner under the pointer.
@MainActor
@Suite(.serialized)
struct IslandMenuPlacementTests {
    @Observable
    final class Size {
        var width: CGFloat = 220
    }

    /// Reads the width in its body, so a change resizes it.
    struct Sized: View {
        let size: Size
        var body: some View { Color.clear.frame(width: size.width, height: 120) }
    }

    private func show(at point: CGPoint, size: Size) throws -> (IslandPopupPresenter, NSWindow, IslandPopupPanel) {
        let screen = try #require(NSScreen.main)
        let parent = NSWindow(
            contentRect: NSRect(
                x: screen.visibleFrame.minX + 40, y: screen.visibleFrame.minY + 40, width: 300, height: 200),
            styleMask: [.titled], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        let presenter = IslandPopupPresenter()
        presenter.point = point
        presenter.alignsLeading = true
        presenter.show(
            Sized(size: size), at: try #require(parent.contentView), edge: .bottom)
        return (presenter, parent, try #require(presenter.shownPanel))
    }

    @Test func nearTheRightEdgeSubmenusOpenToTheLeftAndTheCornerStays() async throws {
        let visible = try #require(NSScreen.main).visibleFrame
        let size = Size()
        let (presenter, parent, panel) = try show(at: CGPoint(x: visible.maxX - 250, y: visible.midY), size: size)
        defer {
            presenter.close()
            parent.close()
        }
        let probe = MenuPanelProbeView()
        var reported: (Bool, CGFloat)?
        probe.report = { reported = ($0, $1) }
        panel.contentView?.addSubview(probe)
        probe.measure()
        #expect(reported?.0 == true && panel.corner != nil && panel.growsLeading)
        #expect(reported.map { abs($0.1 - (panel.frame.maxY - visible.minY)) < 1 } == true)
        // A submenu opens: the panel grows to the left, its top-right corner stays, all on the screen.
        let before = panel.frame
        size.width = 440
        #expect(await eventually { abs(panel.frame.width - 440) < 1 })
        #expect(abs(panel.frame.maxX - before.maxX) < 1 && abs(panel.frame.maxY - before.maxY) < 1)
        #expect(panel.frame.minX >= visible.minX && panel.frame.maxX <= visible.maxX)
    }

    /// The user's look (2026-10-28, New › in the Files menu at the right
    /// edge): a menu wider than the room it was given moves onto the screen.
    @Test func aMenuThatGrowsPastTheEdgeMovesOntoTheScreen() async throws {
        let visible = try #require(NSScreen.main).visibleFrame
        let size = Size()
        let (presenter, parent, panel) = try show(at: CGPoint(x: visible.maxX - 520, y: visible.midY), size: size)
        defer {
            presenter.close()
            parent.close()
        }
        let probe = MenuPanelProbeView()
        panel.contentView?.addSubview(probe)
        probe.measure()
        #expect(panel.corner != nil && !panel.growsLeading)
        size.width = 600
        #expect(await eventually { abs(panel.frame.width - 600) < 1 })
        #expect(panel.frame.minX >= visible.minX && panel.frame.maxX <= visible.maxX + 0.5)
        // The corner kept moved with it: the next size keeps the new place.
        size.width = 560
        #expect(await eventually { abs(panel.frame.width - 560) < 1 })
        #expect(panel.frame.maxX <= visible.maxX + 0.5)
    }

    @Test func withRoomOnTheRightSubmenusOpenThereAndTheTopLeftStays() async throws {
        let visible = try #require(NSScreen.main).visibleFrame
        let size = Size()
        let (presenter, parent, panel) = try show(at: CGPoint(x: visible.minX + 100, y: visible.midY), size: size)
        defer {
            presenter.close()
            parent.close()
        }
        let probe = MenuPanelProbeView()
        var reported: Bool?
        probe.report = { left, _ in reported = left }
        panel.contentView?.addSubview(probe)
        probe.measure()
        #expect(reported == false && panel.corner != nil && !panel.growsLeading)
        let before = panel.frame
        size.width = 440
        #expect(await eventually { abs(panel.frame.width - 440) < 1 })
        #expect(abs(panel.frame.minX - before.minX) < 1 && abs(panel.frame.maxY - before.maxY) < 1)
    }
}
