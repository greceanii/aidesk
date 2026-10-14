import AIDeskCore
import AppKit
import SwiftUI
import Testing

@testable import AIDesk

/// The real window content (`MainWindowView`) in a test window: which
/// terminals it attaches, how many, and that a split never shares one view
/// (03.9, `PERFORMANCE.md`: renderers ≤ visible panes).
@MainActor
@Suite(.serialized)
struct WindowLayoutTests {
    @MainActor
    private final class HostedWindow {
        let window: NSWindow
        let model: AppModel

        init(model: AppModel, size: NSSize = NSSize(width: 1280, height: 760)) {
            self.model = model
            window = NSWindow(
                contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .resizable], backing: .buffered,
                defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: MainWindowView(model: model))
            window.setContentSize(size)
            window.orderFront(nil)
        }

        /// Applies SwiftUI's pending updates now. A window behind other
        /// windows may get them only when it is drawn again.
        func update() {
            window.contentView?.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
        }

        /// Every terminal container in the window, in view order.
        var containers: [TerminalContainerView] {
            func collect(_ view: NSView) -> [TerminalContainerView] {
                (view as? TerminalContainerView).map { [$0] } ?? view.subviews.flatMap(collect)
            }
            return window.contentView.map(collect) ?? []
        }

        /// Surfaces whose view is in the window.
        var shownViews: [NSView] {
            containers.compactMap { container in container.subviews.first }
        }

        func close() {
            window.contentView = nil
            window.close()
        }
    }

    private func stopAll(_ model: AppModel) async {
        await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
    }

    @Test func theSplitShowsTwoDifferentTerminalsAndNoMore() async throws {
        let model = AppModel()
        let project = model.addProject(directory: NSTemporaryDirectory()).id
        let items = try (1...3).map { number in
            try model.addResolvedSession(title: "silent \(number)", in: project) {
                FixtureLaunch.zsh("silent.sh", run: $0)
            }
        }
        let host = HostedWindow(model: model)
        defer { host.close() }
        model.activate(items[0])
        #expect(await eventually { model.runtime.renderingTerminalCount == 1 })

        model.openSplit()
        #expect(await eventually { model.runtime.renderingTerminalCount == 2 })
        let shown = host.shownViews
        #expect(shown.count == 2)
        #expect(Set(shown.map(ObjectIdentifier.init)).count == 2, "two different views")
        #expect(shown.contains { $0 === model.surface(for: items[0])?.view })
        #expect(shown.contains { $0 === model.surface(for: items[1])?.view })
        #expect(host.containers.map(\.role) == [.primary, .secondary])

        // Swaps: the main pane takes the second pane's session and back.
        for index in [1, 0, 2, 0] {
            model.activate(items[index])
            let attached = await eventually {
                host.update()
                return host.containers.first?.surface === model.surface(for: items[index])
            }
            #expect(
                attached,
                "index \(index): roles \(host.containers.map(\.role)), shown \(host.containers.map { c in items.firstIndex { model.surface(for: $0) === c.surface } as Any }), active \(items.firstIndex { $0 === model.activeSession } as Any) secondary \(items.firstIndex { $0 === model.secondarySession } as Any)"
            )
            #expect(model.runtime.renderingTerminalCount == 2)
            let views = host.shownViews
            #expect(Set(views.map(ObjectIdentifier.init)).count == views.count, "no view in two panes")
        }

        model.closeSplit()
        #expect(await eventually { model.runtime.renderingTerminalCount == 1 })
        #expect(model.runtime.liveRuns.count == 3, "closing the split stops nothing")
        #expect(model.runsStarted == 3)
        await stopAll(model)
    }

    /// Many quick switches of tabs and of the second pane: after each one the
    /// panes show exactly the model's sessions (a stale pane would show a
    /// terminal of another tab).
    @Test func panesFollowEverySwitch() async throws {
        let model = AppModel()
        let project = model.addProject(directory: NSTemporaryDirectory()).id
        let items = try (1...4).map { number in
            try model.addResolvedSession(title: "silent \(number)", in: project) {
                FixtureLaunch.zsh("silent.sh", run: $0)
            }
        }
        let host = HostedWindow(model: model)
        defer { host.close() }
        model.activate(items[0])
        model.openSplit()
        var generator = SystemRandomNumberGenerator()
        for step in 0..<100 {
            let item = items.randomElement(using: &generator)!
            if Bool.random(using: &generator) { model.activate(item) } else { model.showInSecondPane(item) }
            let expected = [model.activeSession, model.secondarySession].map { $0.flatMap(model.surface(for:)) }
            let converged = await eventually(.seconds(3)) {
                host.update()
                let shown = host.containers.map(\.surface)
                return shown.count == 2 && zip(shown, expected).allSatisfy { $0 === $1 }
            }
            #expect(converged, "step \(step): the panes do not show the model's sessions")
            if !converged { break }
        }
        await stopAll(model)
    }

    /// 1000 session records and two runs: the popup's data never becomes
    /// terminals; at most the visible panes draw.
    @Test func aThousandRecordsCreateNoTerminal() async throws {
        let model = AppModel()
        let project = model.addProject(directory: NSTemporaryDirectory()).id
        let runs = try (1...2).map { number in
            try model.addResolvedSession(title: "silent \(number)", in: project) {
                FixtureLaunch.zsh("silent.sh", run: $0)
            }
        }
        let records = (1...1000).compactMap { number in
            model.addRecord(
                title: "Record \(number)", provider: .claude, in: project,
                visibility: number.isMultiple(of: 4) ? .archived : .hidden)
        }
        let host = HostedWindow(model: model)
        defer { host.close() }
        model.activate(runs[0])
        model.openSplit()
        #expect(await eventually { model.runtime.renderingTerminalCount == 2 })

        // A record chosen from the popup becomes a tab without a terminal.
        model.activate(records[499])
        #expect(await eventually { model.runtime.renderingTerminalCount == 1 })
        #expect(records.allSatisfy { model.runtime.terminal(for: $0.run) == nil })
        #expect(model.tabs(of: project).count == 3)
        #expect(model.runsStarted == 2)
        #expect(host.containers.count <= 2)
        await stopAll(model)
    }
}

/// The two panes of a split as AppKit sees them: each terminal has its own
/// grid, input and selection (03.9).
@MainActor
@Suite(.serialized)
struct SplitPaneIndependenceTests {
    @Test func inputResizeAndSelectionStayInTheirPane() async throws {
        let harness = RuntimeHarness()
        let (leftRun, left) = try harness.start { FixtureLaunch.interactiveShell(run: $0) }
        let (rightRun, right) = try harness.start { FixtureLaunch.interactiveShell(run: $0) }
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 1200, height: 500))
        let leftPane = TerminalContainerView(frame: NSRect(x: 0, y: 0, width: 400, height: 500))
        let rightPane = TerminalContainerView(frame: NSRect(x: 400, y: 0, width: 800, height: 500))
        rightPane.role = .secondary
        content.addSubview(leftPane)
        content.addSubview(rightPane)
        let window = NSWindow(contentRect: content.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = content
        defer {
            leftPane.detach()
            rightPane.detach()
            window.close()
        }
        leftPane.attach(left.surface)
        rightPane.attach(right.surface)
        #expect(left.size.columns < right.size.columns, "each pane has its own grid")

        // Resizing one pane changes only its grid.
        let rightColumns = right.size.columns
        let leftColumns = left.size.columns
        leftPane.setFrameSize(NSSize(width: 300, height: 500))
        #expect(await eventually { left.size.columns < leftColumns })
        #expect(right.size.columns == rightColumns)

        // Input to the second pane appears only there.
        window.makeFirstResponder(right.view)
        harness.runtime.write(Array("echo only-right\r".utf8), to: rightRun)
        #expect(await eventually { right.lines.contains("only-right") })
        #expect(!left.text.contains("only-right"))
        _ = leftRun

        // Selecting everything in one pane selects nothing in the other.
        right.view.selectAll(nil)
        #expect(right.view.getSelection()?.isEmpty == false)
        #expect(left.view.getSelection()?.isEmpty ?? true)
        await harness.finish()
    }
}
