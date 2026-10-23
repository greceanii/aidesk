import AIDeskCore
import AppKit
import OSLog

/// The typing measurement of phase 10 (10.10, 10.11), run by the Release app
/// with `--data-root <dir> --perf-typing <result.json> --perf-project <folder>`
/// (`Scripts/perf-typing.sh` makes a Git repository there and starts the app
/// like Finder). A PHP file of the repository is open in the editor, the
/// tree has been listed and the Changes tab shows the repository's status,
/// so every cost of saving as you type is counted. Three stages of 60 s:
///
/// - idle: nothing typed;
/// - continuous: a character every 125 ms (8 a second) and never a pause,
///   so only drafts are written;
/// - bursts: 3 s of typing at that pace, then a 2 s pause: an autosave after
///   each burst.
///
/// Each stage reports the app's CPU, the bytes the kernel counts as written
/// to disk by the app, the file's saves and drafts, the Git commands, the
/// tree's listings, the watcher's reports and the main thread's longest stall.
@MainActor
final class PerfTyping {
    struct Options {
        var output: URL
        var project: URL

        init?(arguments: [String]) {
            func value(_ name: String) -> String? {
                guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
                return arguments[index + 1]
            }
            guard let output = value("--perf-typing"), let project = value("--perf-project") else { return nil }
            self.output = URL(filePath: output)
            self.project = URL(filePath: project, directoryHint: .isDirectory)
        }
    }

    private let model: AppModel
    private let options: Options
    private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "perf-typing")
    private var stalls = StallMeter()
    static let stage = Duration.seconds(60)

    init(model: AppModel, options: Options) {
        self.model = model
        self.options = options
    }

    func run() async {
        var result: [String: Any] = [:]
        do {
            try await measure(into: &result)
        } catch {
            result["error"] = "\(error)"
            logger.error("perf-typing failed: \(String(describing: error), privacy: .public)")
        }
        do {
            let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: options.output)
        } catch {
            logger.error("result not written: \(String(describing: error), privacy: .public)")
        }
        RunLoop.main.perform { MainActor.assumeIsolated { NSApp.terminate(nil) } }
    }

    private func measure(into result: inout [String: Any]) async throws {
        // `--perf-typing-control`: the same typing with save as you type off
        // and no drafts, to tell their cost from the editing's own.
        let control = CommandLine.arguments.contains("--perf-typing-control")
        result["control"] = control
        model.editorSettings.setAutosave(!control)
        model.editorSettings.setDelay(EditorSettings.defaultDelay)
        let project = model.addProject(directory: options.project.path).id
        model.shell.sidePanelTab = .files
        model.selectProject(project)
        let window = await MainWindow.ensure(using: model)
        if let window, let screen = NSScreen.screens.first {
            let area = screen.visibleFrame
            window.setFrame(NSRect(x: area.midX - 640, y: area.midY - 380, width: 1280, height: 760), display: true)
        }
        result["screen"] = window?.screen?.localizedName ?? "none"
        model.showFileTree()
        guard let tree = model.fileTree else { throw PerfFiles.PerfError.noTree }
        try await until { tree.rootListing != nil }
        let file = options.project.appending(path: "src/Billing/Invoice.php").path
        guard let document = model.openFile(file) else { throw PerfFiles.PerfError.missing(file) }
        try await until { document.content == .text }
        if control { document.drafts = nil }
        model.showChanges()
        try await until { model.shownGit?.state != nil }
        // Let the opening's watcher reports and statuses pass.
        try await Task.sleep(for: .seconds(5))

        result["idle"] = try await stage(document, tree) { _ in }
        result["continuous"] = try await stage(document, tree) { elapsed in
            self.type(into: document)
            _ = elapsed
        }
        result["bursts"] = try await stage(document, tree) { elapsed in
            // 3 s of typing, then 2 s of pause.
            if elapsed.truncatingRemainder(dividingBy: 5) < 3 { self.type(into: document) }
        }
        // What waits is written before the app quits.
        await document.flush()
        result["writesTotal"] = document.writes
        result["draftWritesTotal"] = document.draftWrites
        result["failedWrites"] = document.failedWrites
        result["dirtyAtEnd"] = document.isDirty
        // The control run leaves its text unsaved: dropped, so Quit asks nothing.
        if control {
            document.discardForClose()
            model.closeDiscarding(document)
        }
    }

    /// One stage: `act` is called every 125 ms with the seconds since its start.
    private func stage(
        _ document: TextDocument, _ tree: FileTree, act: (Double) -> Void
    ) async throws -> [String: Any] {
        let clock = ContinuousClock()
        let before = counters(document, tree)
        stalls.start()
        let start = clock.now
        while clock.now - start < Self.stage {
            let elapsed =
                Double((clock.now - start).components.seconds)
                + Double((clock.now - start).components.attoseconds) / 1e18
            act(elapsed)
            try await Task.sleep(for: .milliseconds(125))
        }
        let wall = clock.now - start
        let worst = stalls.take()
        stalls.stop()
        let after = counters(document, tree)
        let minutes = Double(wall.components.seconds) / 60
        var stage: [String: Any] = [:]
        for (key, value) in after {
            stage[key] = value - (before[key] ?? 0)
        }
        stage["cpuPercent"] = ((after["cpuMs"] ?? 0) - (before["cpuMs"] ?? 0)) / Double(wall.components.seconds) / 10
        stage["diskKBPerMinute"] = ((after["diskBytes"] ?? 0) - (before["diskBytes"] ?? 0)) / 1024 / minutes
        stage["mainThreadWorstStallMs"] = worst
        stage["seconds"] = Double(wall.components.seconds)
        return stage
    }

    private func counters(_ document: TextDocument, _ tree: FileTree) -> [String: Double] {
        let cpu = ResourceUsage.ownCPUTime().components
        return [
            "cpuMs": Double(cpu.seconds) * 1000 + Double(cpu.attoseconds) / 1e15,
            "diskBytes": Double(ProcessCounters.usage()?.diskWritten ?? 0),
            "fileWrites": Double(document.writes),
            "draftWrites": Double(document.draftWrites),
            "gitCommands": Double(model.gitCommands.total),
            "treeListings": Double(tree.listingsStarted),
            "watcherReports": Double(model.fileChangeReports),
            "ownWriteReports": Double(model.ownWriteReports),
        ]
    }

    private var typed = 0

    private func type(into document: TextDocument) {
        let line = document.storage.length
        document.storage.replaceCharacters(
            in: NSRange(location: line, length: 0), with: typed.isMultiple(of: 40) ? "\n// " : "x")
        typed += 1
    }

    private func until(timeout: Duration = .seconds(30), _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now > deadline { throw PerfFiles.PerfError.timeout }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
