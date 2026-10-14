import AIDeskCore
import AppKit
import SwiftUI
import Testing

@testable import AIDesk

/// Pictures of the real window content for the visual comparison with the
/// mockup (03.10): light and dark, the default and the minimum size, the
/// popup. Opt-in: `Scripts/test.sh snapshots` writes them to
/// `validation/03-projects-tabs/raw/snapshots/` (not in Git). They are made
/// from the views in memory, so no screen recording permission is needed;
/// they are not a test of behaviour.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["AIDESK_SNAPSHOTS"] != nil))
struct SnapshotTests {
    private var directory: URL {
        URL(filePath: ProcessInfo.processInfo.environment["AIDESK_SNAPSHOTS"] ?? NSTemporaryDirectory())
    }

    /// Three projects (pinned, grouped, a long name), 24 tabs with long
    /// titles, 1000 records, two live fixture runs in a split.
    private func sampleModel() throws -> (AppModel, [SessionItem]) {
        let model = AppModel()
        let radar = model.addProject(directory: NSTemporaryDirectory()).id
        model.projects.rename(radar, to: "AI Radar")
        model.projects.setPinned(radar, true)
        let stars = model.projects.add(directory: "/private/tmp/aidesk-snapshots/stars").id
        model.projects.rename(stars, to: "STARS.MD")
        model.projects.setGroup(stars, "Clients")
        let lab = model.projects.add(directory: "/private/tmp/aidesk-snapshots/lab").id
        model.projects.rename(lab, to: "Laboratory project with a very long name that does not fit")
        var runs: [SessionItem] = []
        for title in ["Billing", "API review"] {
            runs.append(
                try model.addResolvedSession(title: title, in: radar) {
                    FixtureLaunch.zsh("ticker.sh", ["0.5"], run: $0)
                })
        }
        let titles = [
            "Payment webhook", "Migration review of the subscription tables and the old invoices", "Dev server",
            "Authorization",
        ]
        for number in 0..<22 {
            model.addRecord(
                title: titles[number % titles.count] + (number >= titles.count ? " \(number)" : ""),
                provider: number.isMultiple(of: 3) ? .codex : .claude, in: radar, visibility: .visible)
        }
        for number in 1...1000 {
            model.addRecord(
                title: "Record \(number)", provider: .shell, in: radar,
                visibility: number.isMultiple(of: 4) ? .archived : .hidden)
        }
        model.activate(runs[0])
        return (model, runs)
    }

    private func render(_ view: some View, size: NSSize, dark: Bool, name: String) async throws {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .resizable], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let host = NSHostingView(rootView: view)
        window.contentView = host
        window.setContentSize(size)
        window.orderFront(nil)
        defer {
            window.contentView = nil
            window.close()
        }
        // Layout, then let the terminals draw their output.
        try await Task.sleep(for: .seconds(1.5))
        host.layoutSubtreeIfNeeded()
        let bounds = host.bounds
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: bounds))
        host.cacheDisplay(in: bounds, to: bitmap)
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appending(path: "\(name).png"))
    }

    @Test func windowLightDarkAndMinimum() async throws {
        let (model, runs) = try sampleModel()
        defer {
            Task { await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1)))) }
        }
        try await render(
            MainWindowView(model: model), size: NSSize(width: 1280, height: 760), dark: false, name: "main-light")
        try await render(
            MainWindowView(model: model), size: NSSize(width: 1280, height: 760), dark: true, name: "main-dark")
        try await render(
            MainWindowView(model: model), size: MainWindowView.minimumSize, dark: false, name: "main-minimum")
        model.showInSecondPane(runs[1])
        try await render(
            MainWindowView(model: model), size: NSSize(width: 1280, height: 760), dark: false, name: "split")
        try await render(
            MainWindowView(model: model), size: MainWindowView.minimumSize, dark: false, name: "split-minimum")
        let project = try #require(model.selectedProjectID)
        try await render(
            SessionListPopup(model: model, scope: .project(project)), size: NSSize(width: 620, height: 470),
            dark: false,
            name: "popup")
        try await render(
            SessionListPopup(model: model, scope: .everything), size: NSSize(width: 620, height: 470), dark: true,
            name: "popup-everything-dark")
        await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
    }

    @Test func emptyStates() async throws {
        let model = AppModel()
        await model.loadProjects()
        try await render(
            MainWindowView(model: model), size: MainWindowView.minimumSize, dark: false, name: "no-project")
        model.addProject(directory: NSTemporaryDirectory())
        try await render(
            MainWindowView(model: model), size: MainWindowView.minimumSize, dark: false, name: "empty-project")
    }
}
