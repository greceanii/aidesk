import AIDeskCore
import AppKit
import SwiftUI
import Testing

@testable import AIDesk

/// F24 and F35 (the user, 2026-11-05). A project pinned from its row's menu
/// moved to "Pinned", but its row kept the folder icon and its menu kept
/// "Pin", so it could not be unpinned: in the lazy list with a `ForEach` per
/// section, a row that changed section kept its old values. A newly added
/// project stayed filled as selected after another one was chosen — the same
/// kind of stale row, not reproduced here; these tests keep both in check.
/// The real window content in a test window, in the light theme.
@MainActor
@Suite(.serialized)
struct ProjectPinTests {
    @MainActor
    private final class Hosted {
        let window: NSWindow
        let model: AppModel

        init(_ model: AppModel) {
            self.model = model
            NSApp.appearance = NSAppearance(named: .aqua)
            window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1280, height: 760), styleMask: [.titled, .resizable],
                backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: MainWindowView(model: model))
            window.orderFront(nil)
        }

        func close() {
            window.contentView = nil
            window.close()
            NSApp.appearance = nil
        }

        func settle() async {
            for _ in 0..<5 {
                window.contentView?.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                try? await Task.sleep(for: .milliseconds(50))
            }
        }

        /// The project rows' right-click catchers, top to bottom: the row's
        /// own view, with what its menu says.
        private var projectRows: [(view: SecondaryClickView, menu: [MenuEntry])] {
            func collect(_ view: NSView) -> [SecondaryClickView] {
                (view as? SecondaryClickView).map { [$0] } ?? view.subviews.flatMap(collect)
            }
            var rows: [(SecondaryClickView, [MenuEntry])] = []
            // Only the views a right click can reach, as `SecondaryClicks` picks them.
            let shown = (window.contentView.map(collect) ?? []).filter {
                !$0.isHiddenOrHasHiddenAncestor && $0.visibleArea > 0
            }
            for view in shown {
                view.action?(.zero)
                if let entries = model.shell.islandMenu?.entries, entries.first?.title == "Rename Project…" {
                    rows.append((view, entries))
                }
                model.shell.islandMenu = nil
            }
            // Window coordinates grow upwards.
            return rows.sorted { $0.0.convert($0.0.bounds, to: nil).maxY > $1.0.convert($1.0.bounds, to: nil).maxY }
        }

        /// Runs a row's menu entry, as a click on it does.
        func choose(_ title: String, inRow index: Int) throws {
            let entry = try #require(projectRows[index].menu.first { $0.title == title })
            guard case .action(let action) = entry.kind else {
                Issue.record("\(title) is not an action")
                return
            }
            action()
        }

        /// The working rings in the window, each with its turning animation or not.
        var rings: [Bool] {
            func collect(_ view: NSView) -> [SpinningRingView] {
                (view as? SpinningRingView).map { [$0] } ?? view.subviews.flatMap(collect)
            }
            return (window.contentView.map(collect) ?? []).filter { !$0.isHiddenOrHasHiddenAncestor }.map {
                $0.ring.animation(forKey: SpinningRingView.animationKey) != nil
            }
        }

        /// "Pin" or "Unpin" of each project row, top to bottom.
        var pinTitles: [String] { projectRows.map { $0.menu[1].title } }

        /// Whether each project row, top to bottom, is filled as selected:
        /// its background left of the icon, as drawn.
        func filledRows() throws -> [Bool] {
            let frameView = try #require(window.contentView?.superview)
            let layer = try #require(frameView.layer)
            let bounds = frameView.bounds
            let bitmap = try #require(
                NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: Int(bounds.width), pixelsHigh: Int(bounds.height),
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            bitmap.size = bounds.size
            let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
            layer.render(in: context.cgContext)
            return try projectRows.map { row in
                let frame = row.view.convert(row.view.bounds, to: nil)
                let x = Int(frame.minX + DesignTokens.rowSelectionInset + DesignTokens.space4)
                // The bitmap's rows go from the top.
                let y = Int(bounds.height - frame.midY)
                let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                // The island is white; a selected row is filled (active or inactive colour).
                return color.redComponent < 0.97
            }
        }
    }

    /// The user's list: a group of projects, one chosen.
    private func groupOfFour() -> (AppModel, [ProjectID]) {
        let model = AppModel()
        let ids = ["aimail", "airadar", "aidesk", "calora"].map {
            model.addProject(directory: NSTemporaryDirectory() + "f24-\($0)").id
        }
        for id in ids { model.projects.setGroup(id, "Main") }
        model.selectProject(ids[3])
        return (model, ids)
    }

    @Test func aPinnedRowSaysUnpinAndUnpinsFromItsMenu() async throws {
        let (model, _) = groupOfFour()
        let host = Hosted(model)
        defer { host.close() }
        await host.settle()
        #expect(host.pinTitles == ["Pin", "Pin", "Pin", "Pin"])

        try host.choose("Pin", inRow: 0)
        await host.settle()
        #expect(model.projects.sections.map(\.title) == ["Pinned", "Main"])
        #expect(host.pinTitles == ["Unpin", "Pin", "Pin", "Pin"])

        // Unpinned from the row's own menu, as the user would.
        try host.choose("Unpin", inRow: 0)
        await host.settle()
        #expect(model.projects.sections.map(\.title) == ["Main"])
        #expect(host.pinTitles == ["Pin", "Pin", "Pin", "Pin"])
    }

    /// Pinned, then moved to another group and hidden and shown again: the
    /// row follows each change (the paths of 20.1 the model offers).
    @Test func aRowFollowsGroupsAndHidingAfterAPin() async throws {
        let (model, ids) = groupOfFour()
        let host = Hosted(model)
        defer { host.close() }
        await host.settle()
        model.projects.setPinned(ids[1], true)
        model.projects.setGroup(ids[1], "Other")
        await host.settle()
        #expect(host.pinTitles == ["Unpin", "Pin", "Pin", "Pin"])
        model.setHidden(ids[1], true)
        await host.settle()
        #expect(host.pinTitles == ["Pin", "Pin", "Pin"])
        model.setHidden(ids[1], false)
        model.projects.setPinned(ids[1], false)
        await host.settle()
        #expect(model.projects.sections.map(\.title) == ["Main", "Other"])
        #expect(host.pinTitles == ["Pin", "Pin", "Pin", "Pin"])
    }

    /// F30, the other reading of "in the background": an agent working for a
    /// long time in a project not shown, the window out of sight and the Mac
    /// awake again. Nothing but a report ends "working" (no timer outside the
    /// background work), so its row keeps the turning ring.
    @Test func aWorkingRowKeepsItsRingOutOfSight() async throws {
        let (model, ids) = groupOfFour()
        let host = Hosted(model)
        defer { host.close() }
        let item = try model.addResolvedSession(title: "agent", in: ids[0], provider: .claude) {
            FixtureLaunch.zsh("silent.sh", run: $0)
        }
        defer {
            Task { await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1)))) }
        }
        model.selectProject(ids[3])
        model.receiveTerminalSignal(.programStatus("state=working"), for: item)
        await host.settle()
        #expect(item.indicator == .working)
        #expect(host.rings == [true])
        host.window.orderOut(nil)
        model.focusChanged(windowIsKey: false, appIsActive: false)
        try await Task.sleep(for: .seconds(2))
        model.systemDidWake()
        host.window.orderFront(nil)
        await host.settle()
        #expect(item.indicator == .working)
        #expect(host.rings == [true])
    }

    /// F35: added projects, sorted, moved into a group; the fill follows the
    /// selection.
    @Test func aNewProjectsFillFollowsTheSelection() async throws {
        let (model, ids) = groupOfFour()
        let host = Hosted(model)
        defer { host.close() }
        await host.settle()
        #expect(try host.filledRows() == [false, false, false, true])

        let added = model.addProject(directory: NSTemporaryDirectory() + "f35-new").id
        let second = model.addProject(directory: NSTemporaryDirectory() + "f35-second").id
        await host.settle()
        #expect(try host.filledRows() == [false, false, false, false, false, true])
        model.projects.move(second, before: added)
        model.projects.setGroup(added, "Main")
        await host.settle()
        model.selectProject(ids[0])
        await host.settle()
        #expect(try host.filledRows() == [true, false, false, false, false, false])
    }
}
