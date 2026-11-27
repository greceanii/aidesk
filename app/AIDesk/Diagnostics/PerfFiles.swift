import AIDeskCore
import AIDeskSyntax
import AppKit
import OSLog

/// The file measurements of phase 06, run by the Release app with
/// `--data-root <dir> --perf-files <result.json> --perf-project <folder>`
/// (`Scripts/perf-files.sh` makes the folder and starts the app like Finder):
///
/// - the tree of a large project: the root, `vendor` and `node_modules`
///   listed and drawn, and the listings started;
/// - Copy Path/Reference (phase 22, F41): the right-click menu of a deep
///   file, by the tree and at the screen's right edge, walked with the keys
///   as a user would: the rows passed, the submenu opened, a value copied
///   (to a pasteboard of its own, not the user's); the time of each, the
///   panel's resizes and the longest stall;
/// - Find File: the index (generated folders skipped) and 20 searches;
/// - Find in Files (phase 21): five whole-project searches and a cancel;
/// - opening files: a PHP file just under the highlighting limit (to its
///   text, to its first highlighted page), a JSON file above it (shown plain)
///   and a file above the full-text limit (its start only); the longest
///   stall of the main thread while each opens; 20 edits of the large file;
/// - a watcher storm: 20 000 files created and 5000 changed in the project
///   while the tree shows it: the watcher's reports, the listings, the app's
///   CPU and the longest main-thread stall.
///
/// The main thread's stalls are measured by a timer that should fire every
/// 10 ms: its largest lateness. The window is on the primary screen at
/// 1280 × 760 points, with the side panel's tree, as perf-smoke.
@MainActor
final class PerfFiles {
    struct Options {
        var output: URL
        var project: URL

        init?(arguments: [String]) {
            func value(_ name: String) -> String? {
                guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
                return arguments[index + 1]
            }
            guard let output = value("--perf-files"), let project = value("--perf-project") else { return nil }
            self.output = URL(filePath: output)
            self.project = URL(filePath: project, directoryHint: .isDirectory)
        }
    }

    private let model: AppModel
    private let options: Options
    private let logger = Logger(subsystem: AppModel.bundleIdentifier, category: "perf-files")
    private var stalls = StallMeter()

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
            logger.error("perf-files failed: \(String(describing: error), privacy: .public)")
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
        let clock = ContinuousClock()
        let project = model.addProject(directory: options.project.path).id
        // The details first: the tree is listed when the measurement shows it.
        model.shell.sidePanelTab = .session
        model.selectProject(project)
        let window = await placeWindow()
        result["screen"] = window?.screen?.localizedName ?? "none"
        result["memoryAtStartMB"] = memoryMB()
        try await Task.sleep(for: .seconds(2))
        guard let tree = model.fileTree else { throw PerfError.noTree }

        // The tree: the root, then the two generated folders, each drawn.
        stalls.start()
        var start = clock.now
        model.shell.sidePanelTab = .files
        model.showFileTree()
        try await until { tree.rows.contains { $0.id == LocalFileWorkspace.join(tree.root, "vendor") } }
        window?.displayIfNeeded()
        result["treeRootMs"] = milliseconds(clock.now - start)
        for folder in ["vendor", "node_modules"] {
            let path = LocalFileWorkspace.join(tree.root, folder)
            guard case .entry(let entry, _, _) = tree.rows.first(where: { $0.id == path })?.kind else {
                throw PerfError.missing(folder)
            }
            start = clock.now
            tree.toggle(entry)
            try await until { Self.children(of: path, in: tree) > 0 }
            window?.displayIfNeeded()
            let children = Self.children(of: path, in: tree)
            result["tree.\(folder).ms"] = milliseconds(clock.now - start)
            result["tree.\(folder).rows"] = children
        }
        result["treeListingsStarted"] = tree.listingsStarted
        result["treeRows"] = tree.rows.count
        result["treeMaxStallMs"] = stalls.take()

        // Copy Path/Reference (F41) of a file deep in the project.
        let deep = LocalFileWorkspace.join(tree.root, Self.deepFile)
        if let window {
            let byTree = CGPoint(x: window.frame.maxX - 160, y: window.frame.midY)
            try await copyReference(of: deep, at: byTree, into: &result, key: "menu.tree")
            let folder = (deep as NSString).deletingLastPathComponent
            try await copyReference(of: folder, isDirectory: true, at: byTree, into: &result, key: "menu.folder")
            try await copyReference(of: tree.root, isDirectory: true, at: byTree, into: &result, key: "menu.root")
            if let screen = window.screen {
                let byEdge = CGPoint(x: screen.visibleFrame.maxX - 40, y: window.frame.midY)
                try await copyReference(of: deep, at: byEdge, into: &result, key: "menu.edge")
            }
        }

        // Find File: the index, then 20 searches.
        guard let search = model.fileSearch else { throw PerfError.noTree }
        start = clock.now
        search.query = "controller"
        try await until(timeout: .seconds(120)) {
            if case .ready = search.indexState { !search.results.isEmpty } else { false }
        }
        result["searchFirstMs"] = milliseconds(clock.now - start)
        if case .ready(let files, let isComplete, _) = search.indexState {
            result["searchIndexedFiles"] = files
            result["searchIndexComplete"] = isComplete
        }
        var searches: [Double] = []
        for query in ["bill", "invoice", "pay ctl", "src mod", "zz9", "user", "repo", "event", "order", "job"]
            + ["test", "cache", "api", "http con", "model", "migr", "seed", "mail", "queue", "auth"]
        {
            start = clock.now
            search.query = query
            try await until { search.resultsQuery == query }
            searches.append(milliseconds(clock.now - start))
        }
        result["searchP50Ms"] = percentile(searches, 0.5)
        result["searchP95Ms"] = percentile(searches, 0.95)
        result["searchIndexesBuilt"] = search.indexesBuilt
        result["searchMaxStallMs"] = stalls.take()
        search.query = ""

        // Find in Files (phase 21, F33): whole-project searches off the main
        // thread — the time to the result, what it found, the longest stall —
        // and how soon a cancelled search stops.
        guard let findRoot = model.files?.root else { throw PerfError.noTree }
        let find = model.findInFiles
        let queries: [(name: String, query: TextQuery)] = [
            ("Rare", TextQuery("zz9qq")),
            ("Common", TextQuery("payment")),
            ("Words", TextQuery("paginate", wholeWords: true)),
            ("Regex", TextQuery("class \\w+Job\\d+", matchCase: true, regex: true)),
            ("Case", TextQuery("BillingReportController", matchCase: true)),
        ]
        var finds: [Double] = []
        for (name, query) in queries {
            find.text = query.text
            find.matchCase = query.matchCase
            find.wholeWords = query.wholeWords
            find.regex = query.regex
            start = clock.now
            await find.search(root: findRoot, debounce: .zero)
            let elapsed = milliseconds(clock.now - start)
            finds.append(elapsed)
            result["findInFiles\(name)Ms"] = elapsed
            result["findInFiles\(name)Matches"] = find.result.matchCount
            result["findInFiles\(name)Files"] = find.result.filesWithMatches
            result["findInFiles\(name)Capped"] = find.result.isCapped
        }
        result["findInFilesSearched"] = find.result.filesSearched
        result["findInFilesSkippedLarge"] = find.result.skippedLarge
        result["findInFilesMaxStallMs"] = stalls.take()
        find.text = "qq9zz"
        let cancelled = Task { await find.search(root: findRoot, debounce: .zero) }
        try await Task.sleep(for: .milliseconds(30))
        start = clock.now
        cancelled.cancel()
        await cancelled.value
        result["findInFilesCancelMs"] = milliseconds(clock.now - start)
        result["findInFilesP50Ms"] = percentile(finds, 0.5)
        find.text = ""

        // Opening files: the large PHP text as plain text, then as PHP.
        var memoryBefore = memoryMB()
        _ = try await open("big/BillingReportController.txt", into: &result, key: "openLargePlain")
        result["openLargePlainMemoryDeltaMB"] = memoryMB() - memoryBefore
        memoryBefore = memoryMB()
        let large = try await open("big/BillingReportController.php", into: &result, key: "openLargePHP")
        result["openLargePHPMemoryDeltaMB"] = memoryMB() - memoryBefore
        // 20 edits: each on the main thread, then the new parse and page.
        var edits: [Double] = []
        let revision = large.highlightRevision
        for number in 0..<20 {
            start = clock.now
            large.storage.replaceCharacters(in: NSRange(location: 2000 + number, length: 0), with: "x")
            edits.append(milliseconds(clock.now - start))
            try await Task.sleep(for: .milliseconds(30))
        }
        start = clock.now
        try await until { large.highlightRevision > revision && large.highlight == .ready }
        result["editP95Ms"] = percentile(edits, 0.95)
        result["editRehighlightMs"] = milliseconds(clock.now - start)
        result["editMaxStallMs"] = stalls.take()
        await large.load()
        _ = try await open("big/report.json", into: &result, key: "openLargeJSON")
        _ = try await open("big/dump.sql", into: &result, key: "openPreview")

        // The watcher storm.
        let src = LocalFileWorkspace.join(tree.root, "src")
        if case .entry(let entry, _, _) = tree.rows.first(where: { $0.id == src })?.kind { tree.toggle(entry) }
        try await until { Self.children(of: src, in: tree) > 0 }
        try await Task.sleep(for: .seconds(2))
        let reportsBefore = model.fileChangeReports
        let listingsBefore = tree.listingsStarted
        let counters = model.fileWatcher?.counters
        let cpuBefore = ResourceUsage.ownCPUTime()
        _ = stalls.take()
        start = clock.now
        let root = options.project
        // Another process writes, as an agent or a package manager would: the
        // app's CPU is then only its own handling of the events.
        let written = try await Task.detached(priority: .userInitiated) { try Self.storm(in: root) }.value
        let stormSeconds = clock.now - start
        try await until { tree.rows.contains { $0.id == LocalFileWorkspace.join(src, "storm") } }
        try await Task.sleep(for: .seconds(2))
        let elapsed = clock.now - start
        result["stormFiles"] = written
        result["stormWriteMs"] = milliseconds(stormSeconds)
        result["stormReports"] = model.fileChangeReports - reportsBefore
        result["stormEvents"] = (model.fileWatcher?.counters.events ?? 0) - (counters?.events ?? 0)
        result["stormListings"] = tree.listingsStarted - listingsBefore
        result["stormAppCPUPercent"] = percent(ResourceUsage.ownCPUTime() - cpuBefore, of: elapsed)
        result["stormMaxStallMs"] = stalls.take()
        let quiet = ResourceUsage.ownCPUTime()
        try await Task.sleep(for: .seconds(10))
        result["afterStormAppCPUPercent"] = percent(ResourceUsage.ownCPUTime() - quiet, of: .seconds(10))
        result["memoryAtEndMB"] = memoryMB()
        result["watchedFolders"] = model.fileWatcher?.watchedPaths.count ?? 0
        stalls.stop()
    }

    /// A file with a long path, as in a large application (written by `perf-files.sh`).
    static let deepFile =
        "src/Modules/BillingReporting/Infrastructure/Persistence/Doctrine/Repositories/Quarterly/"
        + "InvoiceAggregates/QuarterlyInvoiceAggregateRepositoryImplementation.php"

    /// The right-click menu of `path` at `point`, walked with the keys to
    /// Copy Path/Reference, its submenu opened and its first value copied.
    private func copyReference(
        of path: String, isDirectory: Bool = false, at point: CGPoint, into result: inout [String: Any], key: String
    ) async throws {
        let clock = ContinuousClock()
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("dev.aidesk.perf-files"))
        pasteboard.clearContents()
        FileActions.pasteboard = pasteboard
        defer { FileActions.pasteboard = .general }
        let entries = MenuEntry.tidy(
            PathActions.entries(
                model: model, path: path, isDirectory: isDirectory, isRoot: path == model.fileTree?.root))
        let choosable = entries.indices.filter { entries[$0].isChoosable }
        guard let copy = entries.firstIndex(where: { $0.title == "Copy Path/Reference" }),
            let presses = choosable.firstIndex(of: copy)
        else { throw PerfError.missing("Copy Path/Reference") }

        _ = stalls.take()
        var start = clock.now
        model.shell.islandMenu = IslandMenuRequest(entries: entries, point: point)
        var panel: IslandPopupPanel?
        try await until(timeout: .seconds(120)) {
            panel = NSApp.windows.lazy.compactMap { $0 as? IslandPopupPanel }.first { $0.isVisible && $0.isKeyWindow }
            return panel != nil
        }
        guard let panel else { throw PerfError.timeout }
        result["\(key).openMs"] = milliseconds(clock.now - start)
        result["\(key).openMaxStallMs"] = stalls.take()

        var resizes = 0
        let observer = NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification, object: panel, queue: .main
        ) { _ in MainActor.assumeIsolated { resizes += 1 } }
        defer { NotificationCenter.default.removeObserver(observer) }

        // Down to the row, each submenu passed opening and closing.
        start = clock.now
        var widths: [Double] = [panel.frame.width]
        for _ in 0...presses {
            Self.press(.down, in: panel)
            try await Task.sleep(for: .milliseconds(60))
            widths.append(panel.frame.width)
        }
        result["\(key).walkWidths"] = widths
        result["\(key).walkMs"] = milliseconds(clock.now - start)
        result["\(key).walkMaxStallMs"] = stalls.take()

        // The row's submenu opened as it was reached; a quiet second: the
        // panel must settle. Then → into the submenu.
        let opened = resizes
        try await Task.sleep(for: .seconds(1))
        result["\(key).resizesAfterOpening"] = resizes - opened
        Self.press(.right, in: panel)
        try await Task.sleep(for: .milliseconds(200))
        result["\(key).submenuWidth"] = panel.frame.width
        result["\(key).submenuMaxStallMs"] = stalls.take()

        start = clock.now
        Self.press(.return, in: panel)
        try await until(timeout: .seconds(120)) { pasteboard.string(forType: .string) == path && !panel.isVisible }
        result["\(key).copyMs"] = milliseconds(clock.now - start)
        try await Task.sleep(for: .milliseconds(500))
        result["\(key).copyMaxStallMs"] = stalls.take()
        result["\(key).resizes"] = resizes
        pasteboard.releaseGlobally()
    }

    private enum Key {
        case down, right, `return`
    }

    /// A key as the keyboard sends it to the menu's panel.
    private static func press(_ key: Key, in panel: NSWindow) {
        let (code, text): (UInt16, String) =
            switch key {
            case .down: (125, String(UnicodeScalar(UInt16(NSDownArrowFunctionKey))!))
            case .right: (124, String(UnicodeScalar(UInt16(NSRightArrowFunctionKey))!))
            case .return: (36, "\r")
            }
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard
                let event = NSEvent.keyEvent(
                    with: type, location: .zero, modifierFlags: key == .return ? [] : [.function, .numericPad],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil,
                    characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)
            else { continue }
            panel.sendEvent(event)
        }
    }

    /// Opens a file and waits for its text and, when it is highlighted, its
    /// first coloured page in the window.
    private func open(_ relative: String, into result: inout [String: Any], key: String) async throws -> TextDocument {
        let clock = ContinuousClock()
        _ = stalls.take()
        let start = clock.now
        guard let document = model.openFile(LocalFileWorkspace.join(options.project.path, relative)) else {
            throw PerfError.missing(relative)
        }
        try await until { document.content != .loading }
        MainWindow.current?.displayIfNeeded()
        result["\(key).textMs"] = milliseconds(clock.now - start)
        if document.language != nil, document.storage.length <= SyntaxHighlighter.sizeLimit {
            try await until { document.highlight == .ready && self.firstPageColoured() }
            result["\(key).highlightedMs"] = milliseconds(clock.now - start)
        }
        result["\(key).bytes"] = document.fileSize
        result["\(key).lines"] = document.lines.count
        result["\(key).truncated"] = document.isTruncated
        if case .plain(let reason) = document.highlight { result["\(key).plainReason"] = reason ?? "" }
        result["\(key).maxStallMs"] = stalls.take()
        return document
    }

    /// The entry rows drawn under a folder.
    private static func children(of folder: String, in tree: FileTree) -> Int {
        tree.rows.filter { row in
            if case .entry = row.kind { return row.id.hasPrefix(folder + "/") }
            return false
        }.count
    }

    /// Whether the editor's text view draws a highlight colour on screen.
    private func firstPageColoured() -> Bool {
        guard let window = MainWindow.current, let textView = Self.find(EditorTextView.self, in: window.contentView),
            let layoutManager = textView.layoutManager, let container = textView.textContainer
        else { return false }
        let glyphs = layoutManager.glyphRange(forBoundingRect: textView.visibleRect, in: container)
        let characters = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var index = characters.location
        while index < NSMaxRange(characters) {
            var effective = NSRange()
            let value = layoutManager.temporaryAttribute(
                .foregroundColor, atCharacterIndex: index, longestEffectiveRange: &effective, in: characters)
            if value != nil { return true }
            index = max(NSMaxRange(effective), index + 1)
        }
        return false
    }

    private static func find<T: NSView>(_ type: T.Type, in view: NSView?) -> T? {
        guard let view else { return nil }
        if let match = view as? T { return match }
        for child in view.subviews {
            if let match = find(type, in: child) { return match }
        }
        return nil
    }

    /// 20 000 new files in `src/storm/<n>/` and 5000 vendor files rewritten,
    /// by a Python process; returns the number of files written.
    nonisolated private static func storm(in root: URL) throws -> Int {
        let script = """
            import os, sys
            root = sys.argv[1]
            count = 0
            for folder in range(200):
                directory = os.path.join(root, "src", "storm", str(folder))
                os.makedirs(directory, exist_ok=True)
                for number in range(100):
                    with open(os.path.join(directory, "Generated%d.php" % number), "w") as f:
                        f.write("<?php // %d\\n" % number)
                    count += 1
            for package in range(50):
                for number in range(100):
                    path = os.path.join(root, "vendor", "vendor%d" % package, "package", "src", "Class%d.php" % number)
                    with open(path, "w") as f:
                        f.write("<?php // changed\\n")
                    count += 1
            print(count)
            """
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/python3")
        process.arguments = ["-I", "-c", script, root.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Int(String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) ?? -1
    }

    private func placeWindow() async -> NSWindow? {
        guard let window = await MainWindow.ensure(using: model), let screen = NSScreen.screens.first else {
            return nil
        }
        let size = NSSize(width: 1280, height: 760)
        let area = screen.visibleFrame
        window.setFrame(
            NSRect(
                x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height),
            display: true)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        return window
    }

    private func until(timeout: Duration = .seconds(60), _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now > deadline { throw PerfError.timeout }
            try await Task.sleep(for: .milliseconds(2))
        }
    }

    private func memoryMB() -> Double {
        Double(ResourceUsage.ownMemory()?.footprint ?? 0) / 1_048_576
    }

    private func milliseconds(_ duration: Duration) -> Double {
        let (seconds, attoseconds) = duration.components
        return ((Double(seconds) * 1000 + Double(attoseconds) / 1e15) * 10).rounded() / 10
    }

    private func percent(_ cpu: Duration, of wall: Duration) -> Double {
        let ratio = milliseconds(cpu) / max(milliseconds(wall), 1)
        return (ratio * 10_000).rounded() / 100
    }

    private func percentile(_ values: [Double], _ fraction: Double) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return -1 }
        return sorted[min(sorted.count - 1, Int((Double(sorted.count) * fraction).rounded(.up)) - 1)]
    }

    enum PerfError: Error {
        case noTree
        case missing(String)
        case timeout
    }
}

/// The main thread's longest stall: a 10 ms timer's largest lateness.
@MainActor
struct StallMeter {
    private var timer: Timer?
    private static var last = ContinuousClock.now
    private static var worst = Duration.zero

    mutating func start() {
        Self.last = .now
        Self.worst = .zero
        let timer = Timer(timeInterval: 0.01, repeats: true) { _ in
            MainActor.assumeIsolated {
                let now = ContinuousClock.now
                Self.worst = max(Self.worst, now - Self.last - .milliseconds(10))
                Self.last = now
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// The worst stall since the last call, in milliseconds.
    mutating func take() -> Double {
        let (seconds, attoseconds) = Self.worst.components
        Self.worst = .zero
        Self.last = .now
        return ((Double(seconds) * 1000 + Double(attoseconds) / 1e15) * 10).rounded() / 10
    }

    mutating func stop() {
        timer?.invalidate()
        timer = nil
    }
}
