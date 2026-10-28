import Foundation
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
