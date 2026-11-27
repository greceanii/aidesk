import AIDeskCore
import AIDeskStore
import AppKit
import ImageIO
import SwiftTerm
import SwiftUI
import Testing

@testable import AIDesk

/// Pictures of the real window content for the visual comparison (14.13):
/// both themes, the default and the minimum size, the split, "All N" and
/// Cmd+K, no project, the problem banner. Opt-in: `Scripts/test.sh
/// snapshots` writes them to `validation/14-design-system/raw/snapshots/`
/// (not in Git). They are not a test of behaviour.
///
/// The window has the style of the app's window (a transparent title bar
/// over a full-size content view) and is drawn from its layer tree inside
/// the test process, so the terminals and the window controls are in the
/// picture and no screen recording permission is needed.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["AIDESK_SNAPSHOTS"] != nil))
struct SnapshotTests {
    private var directory: URL {
        URL(filePath: ProcessInfo.processInfo.environment["AIDESK_SNAPSHOTS"] ?? NSTemporaryDirectory())
    }

    /// Three projects (pinned, grouped, a long name), 24 tabs with long
    /// titles, 1000 records, two live fixture runs with coloured output.
    private func sampleModel() async throws -> (AppModel, [SessionItem]) {
        let model = AppModel()
        // Loaded, as in the app: "Add Project" waits for the list.
        await model.loadProjects()
        let lumen = model.addProject(directory: NSTemporaryDirectory()).id
        model.projects.rename(lumen, to: "lumen-shop")
        model.projects.setPinned(lumen, true)
        let harbor = model.projects.add(directory: "/private/tmp/aidesk-snapshots/harbor").id
        model.projects.rename(harbor, to: "harbor-api")
        model.projects.setGroup(harbor, "Clients")
        let lab = model.projects.add(directory: "/private/tmp/aidesk-snapshots/lab").id
        model.projects.rename(lab, to: "Laboratory project with a very long name that does not fit")
        var runs: [SessionItem] = []
        runs.append(
            try model.addResolvedSession(title: "Billing", in: lumen) {
                FixtureLaunch.zsh("ansi-colors.sh", run: $0)
            })
        runs.append(
            try model.addResolvedSession(title: "API review", in: lumen) {
                FixtureLaunch.zsh("ticker.sh", ["0.5"], run: $0)
            })
        let titles = [
            "Payment webhook", "Migration review of the subscription tables and the old invoices", "Dev server",
            "Authorization",
        ]
        for number in 0..<22 {
            model.addRecord(
                title: titles[number % titles.count] + (number >= titles.count ? " \(number)" : ""),
                provider: number.isMultiple(of: 3) ? .codex : .claude, in: lumen, visibility: .visible)
        }
        for number in 1...1000 {
            model.addRecord(
                title: "Record \(number)", provider: .shell, in: lumen,
                visibility: number.isMultiple(of: 4) ? .archived : .hidden)
        }
        model.activate(runs[0])
        // The pictures of phases 14 and 05 show the session's details.
        model.shell.sidePanelTab = .session
        return (model, runs)
    }

    /// Draws `view` in a window like the app's and writes `<name>.png`.
    private func render(
        _ view: some View, model: AppModel?, size: NSSize, dark: Bool, name: String, chrome: Bool = true
    ) async throws {
        model?.appearance.select(dark ? .dark : .light)
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let style: NSWindow.StyleMask =
            chrome ? [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView] : [.borderless]
        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: 80, y: 80), size: size), styleMask: style, backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        if !chrome {
            window.isOpaque = false
            window.backgroundColor = .clear
        }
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
        let frameView = try #require(host.superview)
        frameView.layoutSubtreeIfNeeded()
        frameView.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        let layer = try #require(frameView.layer)
        let scale = window.backingScaleFactor
        let bounds = frameView.bounds
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * scale), pixelsHigh: Int(bounds.height * scale),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = bounds.size
        // The context already maps points to the bitmap's pixels (`bitmap.size`).
        let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
        layer.render(in: context.cgContext)
        drawTerminals(in: frameView, context: context)
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appending(path: "\(name).png"))
    }

    /// The terminal's text lives in a layer that `render(in:)` cannot read,
    /// so each terminal draws itself on top, clipped like its container.
    private func drawTerminals(in frameView: NSView, context: NSGraphicsContext) {
        var containers: [TerminalContainerView] = []
        func collect(_ view: NSView) {
            if let container = view as? TerminalContainerView { containers.append(container) }
            view.subviews.forEach(collect)
        }
        collect(frameView)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        for container in containers {
            guard let terminal = container.subviews.first, !terminal.bounds.isEmpty,
                let cache = terminal.bitmapImageRepForCachingDisplay(in: terminal.bounds)
            else { continue }
            terminal.cacheDisplay(in: terminal.bounds, to: cache)
            let rect = terminal.convert(terminal.bounds, to: frameView)
            // The container with the terminal's margin (phase 15).
            let box = container.convert(container.bounds, to: frameView)
            NSGraphicsContext.saveGraphicsState()
            let radius = DesignTokens.islandRadius
            let clip = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
            let top = NSRect(x: box.minX, y: box.midY, width: box.width, height: box.height / 2)
            // Only the bottom corners are round: the top of the terminal is inside the island.
            clip.append(NSBezierPath(rect: top))
            clip.windingRule = .nonZero
            clip.addClip()
            // The default background is the layer's colour, not drawn by the view.
            (terminal as? TerminalView)?.nativeBackgroundColor.setFill()
            box.fill()
            // Over the fill: `draw(in:)` would copy the transparent pixels.
            cache.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
        }
    }

    private func stop(_ model: AppModel) async {
        await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
    }

    @Test(arguments: [false, true])
    func windowSplitAndPopups(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        let (model, runs) = try await sampleModel()
        defer {
            NSApp.appearance = nil
            Task { await stop(model) }
        }
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "main-\(theme)")
        // Phase 15: both side columns hidden.
        model.shell.isSidebarVisible = false
        model.shell.isSidePanelVisible = false
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "panels-hidden-\(theme)")
        model.shell.isSidebarVisible = true
        model.shell.isSidePanelVisible = true
        try await render(
            MainWindowView(model: model), model: model, size: MainWindowView.minimumSize, dark: dark,
            name: "minimum-\(theme)")
        model.showInSecondPane(runs[1])
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "split-\(theme)")
        try await render(
            MainWindowView(model: model), model: model, size: MainWindowView.minimumSize, dark: dark,
            name: "split-minimum-\(theme)")
        let project = try #require(model.selectedProjectID)
        try await render(
            IslandPopupChrome { SessionListPopup(model: model, scope: .project(project)) }.padding(20),
            model: model, size: NSSize(width: 680, height: 510), dark: dark, name: "popup-all-\(theme)",
            chrome: false)
        try await render(
            IslandPopupChrome { SessionListPopup(model: model, scope: .everything) }.padding(20),
            model: model, size: NSSize(width: 680, height: 510), dark: dark, name: "popup-search-\(theme)",
            chrome: false)
        await stop(model)
    }

    /// Phase 16, F12: the states of board `Request-Usage-F-States`, and the
    /// island in its window with a live session's report.
    @Test(arguments: [false, true])
    func usageStates(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        let now = Date()
        func at(_ minutes: Double) -> Date { now.addingTimeInterval(minutes * 60) }
        func window(_ used: Int, _ minutes: Double) -> UsageWindow {
            UsageWindow(usedPercent: used, resetsAt: at(minutes))
        }
        func report(_ five: UsageWindow?, _ week: UsageWindow?, minutes: Double = -2) -> ProviderUsage {
            ProviderUsage(
                fiveHour: five, week: week, reportedAt: at(minutes), session: SessionID(UUID()),
                sessionTitle: "Checkout totals")
        }
        func state(
            _ title: String, _ claude: ProviderUsage?, _ codex: ProviderUsage?, folded: Bool = false
        ) -> (String, AppModel) {
            let model = AppModel()
            model.usage.set(claude, for: .claude)
            model.usage.set(codex, for: .codex)
            model.shell.isUsageFolded = folded
            return (title, model)
        }
        let normal = report(window(42, 198), window(62, 2880))
        let codex = report(window(12, 103), window(30, 7200))
        let states = [
            state("Reported", normal, codex),
            state("Nothing yet", nil, nil),
            state("One window", normal, report(window(12, 103), nil)),
            state("High", report(window(84, 198), window(62, 2880)), nil),
            state("Critical and limit", report(window(97, 198), window(100, 2880)), nil),
            state("Reset passed", report(window(42, -30), window(62, 2880), minutes: -72), nil),
            state("An old report", report(window(42, 198), window(62, 2880), minutes: -180), nil),
            state("Folded", normal, codex, folded: true),
            state(
                "Folded, high", report(window(97, 198), window(62, 2880)), report(window(84, 103), nil),
                folded: true),
        ]
        let gallery = LazyVGrid(
            columns: Array(repeating: GridItem(.fixed(260), spacing: 16), count: 5), alignment: .leading, spacing: 16
        ) {
            ForEach(states, id: \.0) { title, model in
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(DesignTokens.secondaryFont).foregroundStyle(DesignTokens.textSecondary)
                    UsageIsland(model: model)
                        .frame(height: model.shell.isUsageFolded ? DesignTokens.barHeight : 330)
                        .island()
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(DesignTokens.windowBackground)
        try await render(
            gallery, model: nil, size: NSSize(width: 1400, height: 760), dark: dark, name: "usage-\(theme)")
        let (model, runs) = try await sampleModel()
        defer {
            NSApp.appearance = nil
            Task { await stop(model) }
        }
        model.usage.set(
            ProviderUsage(
                fiveHour: window(42, 198), week: window(84, 2880), reportedAt: at(-1), session: runs[0].id,
                sessionTitle: runs[0].title), for: .claude)
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "usage-window-\(theme)")
        await stop(model)
    }

    /// Phase 04: the agent states in tabs and rows, an unread ring, a
    /// project badge, the Attention section and the banner of a session
    /// waiting in another project.
    @Test(arguments: [false, true])
    func attentionStates(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        let root = URL(filePath: "/tmp/aidesk-snap-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["lumen", "harbor"] {
            try FileManager.default.createDirectory(at: root.appending(path: name), withIntermediateDirectories: true)
        }
        let model = AppModel(agentEventsRoot: root)
        defer {
            NSApp.appearance = nil
            model.hub.stop()
        }
        await model.loadProjects()
        let lumen = model.addProject(directory: root.appending(path: "lumen").path).id
        model.projects.rename(lumen, to: "lumen-shop")
        let harbor = model.addProject(directory: root.appending(path: "harbor").path).id
        model.projects.rename(harbor, to: "harbor-api")
        func agent(_ title: String, _ provider: SessionProvider, in project: ProjectID) throws -> SessionItem {
            let actions = root.appending(path: "agents").appending(path: title).path
            let environment = model.hub.endpoint?.environment ?? [:]
            return try model.addResolvedSession(title: title, in: project, provider: provider) { run in
                ResolvedLaunch(
                    executable: "/bin/zsh",
                    arguments: ["-f", FixturePaths.fixture("agent-events.sh"), actions, provider.rawValue],
                    workingDirectory: root.path,
                    environment: ChildEnvironment.make(
                        appEnvironment: ["HOME": NSHomeDirectory()], path: "/usr/bin:/bin", lang: "en_US.UTF-8",
                        run: run, agent: environment),
                    hooks: .attached)
            }
        }
        let plays: [(String, SessionProvider, ProjectID, [String])] = [
            ("Billing webhook", .claude, lumen, ["hook UserPromptSubmit"]),
            ("Migration review", .claude, lumen, ["hook UserPromptSubmit", "hook PermissionRequest"]),
            ("Release notes", .codex, lumen, ["hook UserPromptSubmit", "hook Stop"]),
            ("Flaky test", .claude, lumen, ["hook UserPromptSubmit", "hook StopFailure"]),
            ("Ready", .claude, lumen, ["hook SessionStart"]),
            ("Dev server", .shell, lumen, []),
            ("Checkout", .codex, harbor, ["hook UserPromptSubmit", "hook PermissionRequest"]),
        ]
        var items: [SessionItem] = []
        for (title, provider, project, lines) in plays {
            let item = try agent(title, provider, in: project)
            items.append(item)
            let directory = root.appending(path: "agents").appending(path: title)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for (index, line) in lines.enumerated() {
                try line.write(
                    to: directory.appending(path: String(format: "%02d.event", index)), atomically: true,
                    encoding: .utf8)
            }
        }
        #expect(
            await eventually { items[6].agentStatus.state == .waitingForInput && items[3].agentStatus.state == .error })
        model.shell.isWindowOpen = true
        model.activate(items[0])
        model.shell.sidePanelTab = .session
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "attention-\(theme)")
        try await render(
            IslandPopupChrome { SessionListPopup(model: model, scope: .project(lumen)) }.padding(20),
            model: model, size: NSSize(width: 680, height: 360), dark: dark, name: "attention-popup-\(theme)",
            chrome: false)
        await stop(model)
    }

    /// Phase 05: a restored session's history with Resume, the split with a
    /// run of this launch that ended, and a lost run's interrupted recording.
    @Test(arguments: [false, true])
    func historyAndResume(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        let root = FileManager.default.temporaryDirectory.appending(
            path: "aidesk-snap-history-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        defer {
            NSApp.appearance = nil
            try? FileManager.default.removeItem(at: root)
        }
        let paths = AppPaths(root: root.appending(path: "data"), caches: root.appending(path: "caches"))
        let folder = root.appending(path: "lumen-shop")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func launch() throws -> AppModel {
            let model = AppModel(
                host: LoginShellLaunchProfileResolver.Host(
                    loginShell: nil, homeDirectory: NSHomeDirectory(), appEnvironment: [:], lang: "en_US.UTF-8"),
                store: try SQLiteSessionStore(url: paths.metadataDatabase), recordings: paths)
            model.shell.isWindowOpen = true
            model.shell.sidePanelTab = .session
            return model
        }
        let first = try launch()
        await first.loadProjects()
        let project = first.addProject(directory: folder.path).id
        first.projects.rename(project, to: "lumen-shop")
        let agent = try first.addResolvedSession(title: "Billing webhook", in: project, provider: .claude) {
            FixtureLaunch.zsh("ansi-colors.sh", in: folder.path, run: $0)
        }
        agent.providerSessionRef = ProviderSessionRef(provider: .claude, value: "4f3c2a10-0000-4000-8000-000000000001")
        let lost = try first.addResolvedSession(title: "Dev server", in: project) {
            FixtureLaunch.zsh("ticker.sh", ["0.2"], in: folder.path, run: $0)
        }
        let terminal = try #require(first.runtime.terminal(for: agent.run))
        #expect(await eventually { terminal.text.contains("ANSI-READY") })
        first.runtime.write(Array("done\r".utf8), to: agent.run)
        #expect(await eventually(.seconds(10)) { !agent.isLive && agent.recorder == nil })
        try await Task.sleep(for: .seconds(1))
        lost.recorder?.flushNow()
        first.activate(agent)
        await first.persistence.flush()

        let second = try launch()
        await second.loadProjects()
        let ended = try second.addResolvedSession(title: "Tests", in: project) {
            FixtureLaunch.zsh("exit-with.sh", ["0"], in: folder.path, run: $0)
        }
        #expect(await eventually(.seconds(10)) { ended.hasEndedRun })
        let history = try #require(second.session(agent.id))
        second.activate(history)
        try await render(
            MainWindowView(model: second), model: second, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "history-\(theme)")
        second.showInSecondPane(ended)
        try await render(
            MainWindowView(model: second), model: second, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "history-ended-split-\(theme)")
        second.closeSplit()
        second.activate(try #require(second.session(lost.id)))
        try await render(
            MainWindowView(model: second), model: second, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "history-interrupted-\(theme)")
        await stop(first)
        await stop(second)
    }

    /// Phase 06: the tree of a fixture project (generated folders, a link
    /// back into its branch), a highlighted PHP file being edited, the
    /// conflict banner after an external change, and the file search.
    @Test(arguments: [false, true])
    func filesAndEditor(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        let fixture = try FileFixtures.project(named: "lumen-shop")
        defer {
            NSApp.appearance = nil
            try? FileManager.default.removeItem(at: fixture.deletingLastPathComponent())
        }
        let model = AppModel()
        await model.loadProjects()
        let project = model.addProject(directory: fixture.path).id
        model.projects.rename(project, to: "lumen-shop")
        let shell = try model.addResolvedSession(title: "Billing", in: project) {
            FixtureLaunch.zsh("ansi-colors.sh", in: fixture.path, run: $0)
        }
        model.activate(shell)
        model.showFileTree()
        let tree = try #require(model.fileTree)
        #expect(await eventually { !tree.rows.isEmpty })
        for folder in ["app", "app/Http", "app/Http/Controllers"] {
            let path = LocalFileWorkspace.join(tree.root, folder)
            #expect(await eventually { tree.rows.contains { $0.id == path } })
            if case .entry(let entry, _, _) = tree.rows.first(where: { $0.id == path })?.kind { tree.toggle(entry) }
        }
        let document = try #require(model.openFile(LocalFileWorkspace.join(tree.root, FileFixtures.controller)))
        #expect(await eventually { document.highlight == .ready })
        // Drawn with save as you type on, but this document waits: the
        // conflict below needs its edit unsaved however long a render takes.
        document.settings = nil
        document.storage.replaceCharacters(in: NSRange(location: 6, length: 0), with: "// Edited here.\n")
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "files-editor-\(theme)")
        try "<?php // changed by another program\n".write(
            to: fixture.appending(path: FileFixtures.controller), atomically: true, encoding: .utf8)
        #expect(await document.save() == .conflict)
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "files-conflict-\(theme)")
        model.fileSearch?.query = "bill"
        #expect(await eventually { !(model.fileSearch?.results.isEmpty ?? true) })
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "files-search-\(theme)")
        // Phase 15 board 6.2: the Changes tab of a folder without Git.
        model.showChanges()
        #expect(await eventually { model.shownGit?.state == .noRepository })
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "git-no-repository-\(theme)")
        await stop(model)
    }

    /// Phase 11 (the user's list before the beta day): a project whose
    /// folder holds three repositories, the branch popup with one
    /// repository's list open beside it, and a repository row's menu.
    @Test(arguments: [false, true])
    func repositoriesAndBranches(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        let repo = try await GitRepoFixture(name: "lumen-suite")
        defer {
            NSApp.appearance = nil
            repo.remove()
        }
        try repo.write(".gitignore", "lumen-app/\nlumen-landing/\n")
        try repo.write("README.md", "# Suite\n")
        try await repo.commitAll()
        try await repo.run("branch", "release")
        for (name, branches) in [
            ("lumen-app", ["f30c-site-icons", "f30a-icons-meta", "f28b-lead-delete"]),
            ("lumen-landing", ["f30b-locale-urls", "main"]),
        ] {
            let folder = LocalFileWorkspace.join(repo.root, name)
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            try await repo.run("init", "-q", "-b", branches[0], in: folder)
            try repo.write("index.php", "<?php\n", in: folder)
            try await repo.run("add", "-A", in: folder)
            try await repo.run("commit", "-q", "-m", name, in: folder)
            for branch in branches.dropFirst() { try await repo.run("branch", branch, in: folder) }
            try await repo.run("switch", "-q", branches[1], in: folder)
            try await repo.run("switch", "-q", branches[0], in: folder)
        }
        try repo.write("lumen-app/SiteIcons.php", "<?php\n")
        // Worktrees nested under their repositories' rows.
        try await repo.run(
            "worktree", "add", "-q", "-b", "f31-cache-headers", repo.sibling("lumen-app-f31"),
            in: LocalFileWorkspace.join(repo.root, "lumen-app"))
        try await repo.run("worktree", "add", "-q", "-b", "f29-release-notes", repo.sibling("lumen-suite-f29"))
        let model = AppModel(gitTool: repo.tool)
        await model.loadProjects()
        let project = model.addProject(directory: repo.root)
        model.projects.rename(project.id, to: "lumen-suite")
        _ = try model.addResolvedSession(title: "Site icons", in: project.id, provider: .claude) {
            FixtureLaunch.zsh("ansi-colors.sh", in: repo.root, run: $0)
        }
        #expect(
            await eventually {
                model.branchRepositories.count == 3 && model.worktreeEntries(of: project.id).count == 2
                    && model.projectRepositories.shownRepositories(of: project.id).contains { !$0.worktrees.isEmpty }
            })
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "repositories-\(theme)")
        let app = try #require(model.branchRepositories.first { $0.name == "lumen-app" })
        try await render(
            BranchPopup(model: model, opening: app.id).padding(20), model: model,
            size: NSSize(width: 900, height: 520), dark: dark, name: "branch-popup-\(theme)", chrome: false)
        // A worktree row's right click: an Islands menu with a submenu open (the user, 2026-10-28).
        let worktree = try #require(model.worktreeEntries(of: project.id).first { $0.isWorktree })
        let menu = WorktreeActions.entries(model: model, target: WorktreeTarget(project: project.id, entry: worktree))
        try await render(
            IslandMenuView(entries: menu, opening: [0]) {}.padding(20), model: model,
            size: NSSize(width: 560, height: 300), dark: dark, name: "island-menu-\(theme)", chrome: false)
        // A file's right click in Files, Copy Path/Reference open: each form with its value.
        let files = PathActions.entries(
            model: model, path: LocalFileWorkspace.join(project.rootPath, "lumen-app/README.md"))
        let copy = try #require(MenuEntry.tidy(files).firstIndex { $0.title == "Copy Path/Reference" })
        try await render(
            IslandMenuView(entries: files, opening: [copy]) {}.padding(20), model: model,
            size: NSSize(width: 820, height: 420), dark: dark, name: "copy-reference-\(theme)", chrome: false)
        // A repository row's right click: the same look, with the row's actions.
        let row = try #require(model.projectRepositories.repository(at: app.id, in: project.id))
        let request = RepositoryPopupRequest(repository: app, project: project.id, row: row, point: .zero)
        try await render(
            BranchPopup(model: model, request: request).padding(20), model: model,
            size: NSSize(width: 440, height: 480), dark: dark, name: "repository-popup-\(theme)", chrome: false)
        await stop(model)
    }

    /// The user's airadar (2026-10-28): the project's folder is a linked
    /// worktree of a repository whose main folder and another worktree are
    /// elsewhere, and holds a repository with a worktree of its own; only the
    /// worktree opened in the project is under its repository's row.
    @Test(arguments: [false])
    func linkedWorktreeProject(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        let combined = try await GitRepoFixture(name: "combined")
        defer {
            NSApp.appearance = nil
            combined.remove()
        }
        try combined.write(".gitignore", "lumen-app/\n")
        try combined.write("README.md", "# Combined\n")
        try await combined.commitAll()
        let folder = combined.sibling("lumen")
        try await combined.run("worktree", "add", "-q", "--detach", folder)
        try await combined.run("worktree", "add", "-q", "-b", "stars", combined.sibling("starsinfloo"))
        let app = LocalFileWorkspace.join(folder, "lumen-app")
        try FileManager.default.createDirectory(atPath: app, withIntermediateDirectories: true)
        try await combined.run("init", "-q", "-b", "production", in: app)
        try combined.write("index.php", "<?php\n", in: app)
        try await combined.run("add", "-A", in: app)
        try await combined.run("commit", "-q", "-m", "app", in: app)
        try await combined.run(
            "worktree", "add", "-q", "-b", "f18c-search", combined.sibling("lumen-app-f18c"), in: app)
        let model = AppModel(gitTool: combined.tool)
        await model.loadProjects()
        // Another project at a worktree of the same repository: its tree lists the same folders.
        let stars = model.addProject(directory: combined.sibling("starsinfloo"))
        #expect(await eventually { model.worktreeEntries(of: stars.id).count == 3 })
        let project = model.addProject(directory: folder)
        #expect(await eventually { model.projectRepositories.shownRepositories(of: project.id).count == 2 })
        // As the IDE, a repository's row holds only the worktrees opened in the
        // project: here the other one, which is in the first project's tree too.
        _ = await model.attachWorktree(at: combined.sibling("starsinfloo"), to: project)
        let list = model.projectRepositories.shownRepositories(of: project.id)
        #expect(model.worktreeEntries(of: list[0], in: project.id).count == 1)
        #expect(model.worktreeEntries(of: list[1], in: project.id).isEmpty)
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "linked-worktree-\(theme)")
        await stop(model)
    }

    /// Phase 07: the Changes tab and a PHP diff in a worktree of a fixture repository.
    @Test(arguments: [false, true])
    func gitChangesAndDiff(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        let repo = try await GitRepoFixture(name: "lumen-shop")
        defer {
            NSApp.appearance = nil
            repo.remove()
        }
        for (path, text) in FileFixtures.files where !path.hasPrefix("vendor") && !path.hasPrefix("node_modules") {
            try repo.write(path, text)
        }
        try await repo.commitAll()
        let worktree = repo.sibling("lumen-shop.worktrees/fix-cart")
        try await repo.run("worktree", "add", "-q", "-b", "fix/billing", worktree)
        let controller = (FileFixtures.files[FileFixtures.controller] ?? "")
            .replacingOccurrences(of: "->latest()", with: "->latest('paid_at')")
            .replacingOccurrences(
                of: "    public const PAGE_SIZE = 20;\n",
                with: "    public const PAGE_SIZE = 50;\n    public const MAX = 200;\n")
        try repo.write(FileFixtures.controller, controller, in: worktree)
        try repo.write("routes/api.php", "<?php\n", in: worktree)
        try await repo.run("add", "routes/api.php", in: worktree)
        try repo.write("docs/billing.md", "# Billing\n", in: worktree)
        let model = AppModel(gitTool: repo.tool)
        await model.loadProjects()
        let project = model.addProject(directory: repo.root)
        model.projects.rename(project.id, to: "lumen-shop")
        let workspace = try await model.attachWorktree(at: worktree, to: project).get()
        let shell = try model.addResolvedSession(title: "Billing fix", in: project.id, workspace: workspace.id) {
            FixtureLaunch.zsh("ansi-colors.sh", in: worktree, run: $0)
        }
        model.activate(shell)
        model.showChanges()
        let git = try #require(model.shownGit)
        #expect(await eventually { git.status != nil })
        let change = try #require(git.status?.changes(in: .unstaged).first)
        model.openDiff(change, in: .unstaged)
        let diff = try #require(model.documents.selectedDiff(of: workspace.id))
        #expect(await eventually { !diff.spans.isEmpty })
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "git-diff-\(theme)")
        // Phase 15: the same changes grouped by directory, kept for this launch only.
        model.changesGrouping.setGrouped(project.id, true)
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "git-grouped-\(theme)")
        // Board 6.4: the New Session in Worktree sheet.
        try await render(
            WorktreeSheet(model: model, project: project), model: model, size: NSSize(width: 560, height: 560),
            dark: dark, name: "worktree-sheet-\(theme)")
        await stop(model)
    }

    /// Phase 08: the Timeline tab of a working agent with its task time in
    /// the pane header and the status bar, a note, and an ended run's row
    /// opened in its history at that moment.
    @Test(arguments: [false, true])
    func timeline(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        let root = URL(filePath: "/tmp/aidesk-snap-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let project = root.appending(path: "lumen")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        let paths = AppPaths(root: root.appending(path: "data"), caches: root.appending(path: "caches"))
        let model = AppModel(
            store: try SQLiteSessionStore(url: paths.metadataDatabase), recordings: paths, agentEventsRoot: root)
        defer {
            NSApp.appearance = nil
            model.hub.stop()
        }
        await model.loadProjects()
        let lumen = model.addProject(directory: project.path).id
        model.projects.rename(lumen, to: "lumen-shop")
        let actions = root.appending(path: "agents/Billing")
        try FileManager.default.createDirectory(at: actions, withIntermediateDirectories: true)
        let environment = model.hub.endpoint?.environment ?? [:]
        let agent = try model.addResolvedSession(title: "Billing webhook", in: lumen, provider: .claude) { run in
            ResolvedLaunch(
                executable: "/bin/zsh",
                arguments: ["-f", FixturePaths.fixture("agent-events.sh"), actions.path, "claude"],
                workingDirectory: project.path,
                environment: ChildEnvironment.make(
                    appEnvironment: ["HOME": NSHomeDirectory()], path: "/usr/bin:/bin", lang: "en_US.UTF-8", run: run,
                    agent: environment),
                hooks: .attached)
        }
        for (index, line) in [
            "hook SessionStart", "hook UserPromptSubmit", "hook PermissionRequest", "hook PostToolUse", "hook Stop",
            "hook UserPromptSubmit",
        ].enumerated() {
            try line.write(
                to: actions.appending(path: String(format: "%02d.event", index)), atomically: true, encoding: .utf8)
            try await Task.sleep(for: .milliseconds(400))
        }
        #expect(await eventually { agent.hasOpenTask })
        model.shell.isWindowOpen = true
        model.activate(agent)
        model.showTimelineTab()
        model.showTimeline(of: agent)
        let timeline = try #require(model.timeline)
        #expect(await eventually { timeline.timeline.tasks.count == 2 })
        if let start = timeline.timeline.entries.first(where: { $0.title == "Task started" }) {
            model.addNote("Check the webhook signature before the release", about: start, in: agent)
            model.select(timeline.timeline.entries.first { $0.title == "Task finished" }, in: agent)
        }
        try await Task.sleep(for: .seconds(2))
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "timeline-\(theme)")

        // An ended run: its row opens the recording at that moment.
        let ticker = try model.addResolvedSession(title: "Dev server", in: lumen) {
            FixtureLaunch.zsh("ticker.sh", ["0.1"], in: project.path, run: $0)
        }
        model.activate(ticker)
        try await Task.sleep(for: .seconds(2))
        model.inputSubmitted(ticker)
        try await Task.sleep(for: .seconds(2))
        await model.stopAll(mode: .forced(.standard))
        #expect(await eventually { !ticker.isLive && ticker.recorder == nil })
        model.showTimeline(of: ticker)
        let tickerTimeline = try #require(model.timeline)
        #expect(await eventually { tickerTimeline.timeline.entries.contains { $0.category == .input } })
        model.select(tickerTimeline.timeline.entries.first { $0.category == .input }, in: ticker)
        #expect(await eventually { model.historyFocus[ticker.id] != nil })
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "timeline-history-\(theme)")
        await stop(model)
    }

    @Test(arguments: [false, true])
    func emptyStatesAndTheProblemBanner(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        defer { NSApp.appearance = nil }
        let model = AppModel()
        await model.loadProjects()
        try await render(
            MainWindowView(model: model), model: model, size: MainWindowView.minimumSize, dark: dark,
            name: "no-project-\(theme)")
        model.addProject(directory: NSTemporaryDirectory())
        model.projects.problem = "The project list could not be saved: the disk is full. The change is kept in memory."
        try await render(
            MainWindowView(model: model), model: model, size: MainWindowView.minimumSize, dark: dark,
            name: "problem-banner-\(theme)")
        // Board 8.1: Settings, with the Terminal font size of phase 15 and the Editor of phase 10.
        try await render(
            SettingsView(
                settings: AttentionSettings(store: nil), recordings: RecordingSettings(store: nil),
                persistence: model.persistence, terminalFont: model.terminalFont, editor: model.editorSettings),
            model: model, size: NSSize(width: 560, height: 860), dark: dark, name: "settings-\(theme)")
    }

    /// Phase 21 (the first week's features): tab groups (one collapsed),
    /// a README in Split with the find bar, and the popups of Find in Files,
    /// Go to File and the notification history.
    @Test(arguments: [false, true])
    func weekOneFeatures(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        defer { NSApp.appearance = nil }
        let model = AppModel()
        await model.loadProjects()
        let folder = try FileFixtures.project(named: "lumen-shop")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(
            at: folder.appending(path: "src/Cart"), withIntermediateDirectories: true)
        try Data(
            """
            <?php
            final class Totals
            {
                // keep the rounding of the currency, not two decimals
                public function total(): Money { return Money::round($this->sum, $this->currency); }
            }

            """.utf8
        ).write(to: folder.appending(path: "src/Cart/Totals.php"))
        try Data(
            """
            # Lumen Shop

            Checkout and cart for the [Lumen](https://lumen.example) stores. The checkout keeps the currency's rounding.

            ## Setup

            - PHP 8.3 and Composer
            - `composer install`
            - [x] the checkout tests

            | Command | What |
            |---|---|
            | `make test` | The unit tests |
            | `make checkout` | The checkout flow |

            ```php
            Money::round($sum, $currency);
            ```

            > The checkout never stores card numbers.

            """.utf8
        ).write(to: folder.appending(path: "README.md"))
        let project = model.addProject(directory: folder.path).id
        model.projects.rename(project, to: "lumen-shop")
        var runs: [SessionItem] = []
        for title in ["Billing", "API review", "Checkout", "Coupons", "Docs"] {
            runs.append(
                try model.addResolvedSession(title: title, in: project) {
                    FixtureLaunch.zsh("ansi-colors.sh", in: folder.path, run: $0)
                })
        }
        model.activate(runs[0])
        let api = model.addTabToNewGroup(runs[0])
        model.addTab(runs[1], to: api)
        model.renameTabGroup(api, in: project, to: "API")
        model.recolorTabGroup(api, in: project, to: .blue)
        let cart = model.addTabToNewGroup(runs[2])
        model.addTab(runs[3], to: cart)
        model.renameTabGroup(cart, in: project, to: "Cart")
        model.recolorTabGroup(cart, in: project, to: .orange)
        model.toggleTabGroup(cart, in: project)
        model.shell.editingTabGroup = nil
        model.activate(runs[0])
        let readme = try #require(model.openFile(folder.appending(path: "README.md").path))
        #expect(await eventually { readme.content == .text })
        model.setMarkdownMode(.split, of: readme)
        readme.find.show(selection: nil)
        readme.find.text = "checkout"
        if let first = await readme.find.refresh(in: readme.storage.string) { readme.reveal(first) }
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "week-one-main-\(theme)")

        let root = try #require(model.files?.root)
        model.findInFiles.text = "round"
        await model.findInFiles.search(root: root, debounce: .zero)
        try await render(
            IslandPopupChrome { FindInFilesPopup(model: model) }, model: model,
            size: NSSize(width: FindInFilesPopup.width, height: FindInFilesPopup.height), dark: dark,
            name: "find-in-files-\(theme)", chrome: false)
        let search = try #require(model.fileSearch)
        search.query = "bill"
        #expect(await eventually { !search.results.isEmpty })
        try await render(
            IslandPopupChrome { GoToFilePopup(model: model, search: search) }, model: model,
            size: NSSize(width: GoToFilePopup.width, height: 420), dark: dark, name: "go-to-file-\(theme)",
            chrome: false)
        let now = Date.now
        for (index, title) in ["Claude Code needs permission", "Codex finished", "Claude Code is waiting for a reply"]
            .enumerated()
        {
            model.remember(
                SavedNotice(
                    session: runs[index].id, title: title, sessionTitle: runs[index].session.title,
                    project: "lumen-shop", date: now.addingTimeInterval(Double(-600 * (2 - index)))))
        }
        try await render(
            IslandPopupChrome { NotificationHistoryPopup(model: model) }, model: model,
            size: NSSize(width: 290, height: 300), dark: dark, name: "notification-history-\(theme)",
            chrome: false)
        await stop(model)
    }

    /// Phase 22 (F38): a picture at Fit, an SVG in Split with what it
    /// refers to outside left out, and a file that is not a valid picture.
    @Test(arguments: [false, true])
    func images(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        defer { NSApp.appearance = nil }
        let model = AppModel()
        await model.loadProjects()
        let folder = try FileFixtures.project(named: "lumen-shop")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let images = folder.appending(path: "public/img")
        try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
        // A landscape: a sky, a sun and two hills, with a transparent margin.
        let width = 1600
        let height = 900
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.53, green: 0.72, blue: 0.92, alpha: 1))
        context.fill(CGRect(x: 40, y: 40, width: width - 80, height: height - 80))
        context.setFillColor(CGColor(red: 1, green: 0.95, blue: 0.75, alpha: 1))
        context.fillEllipse(in: CGRect(x: 1150, y: 560, width: 180, height: 180))
        for (color, peaks) in [
            (CGColor(red: 0.25, green: 0.48, blue: 0.38, alpha: 1), [(40, 360), (420, 620), (760, 400), (1560, 560)]),
            (CGColor(red: 0.18, green: 0.36, blue: 0.29, alpha: 1), [(40, 200), (500, 380), (1100, 240), (1560, 300)]),
        ] {
            context.setFillColor(color)
            context.move(to: CGPoint(x: 40, y: 40))
            for (x, y) in peaks { context.addLine(to: CGPoint(x: x, y: y)) }
            context.addLine(to: CGPoint(x: 1560, y: 40))
            context.fillPath()
        }
        let destination = try #require(
            CGImageDestinationCreateWithURL(
                images.appending(path: "hero-spring.png") as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))
        try Data(
            """
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">
              <rect x="7" y="14" width="34" height="28"
                rx="6" fill="#3369DB"/>
              <path d="M16 18v-4a8 8 0 0 1 16 0v4"
                stroke="#3369DB" stroke-width="3.4" fill="none"/>
              <circle cx="18" cy="24" r="2.4" fill="#fff"/>
              <circle cx="30" cy="24" r="2.4" fill="#fff"/>
              <path d="M17 31c2 3 12 3 14 0" stroke="#fff" stroke-width="2.4" fill="none"/>
              <image href="https://cdn.example/badge.png" width="4" height="4"/>
            </svg>

            """.utf8
        ).write(to: images.appending(path: "cart-bag.svg"))
        try Data("not a picture".utf8).write(to: images.appending(path: "logo@2x.png"))
        let project = model.addProject(directory: folder.path).id
        model.projects.rename(project, to: "lumen-shop")
        let run = try model.addResolvedSession(title: "Images", in: project) {
            FixtureLaunch.zsh("ansi-colors.sh", in: folder.path, run: $0)
        }
        model.activate(run)
        for (name, picture) in [("hero-spring.png", "picture"), ("cart-bag.svg", "svg"), ("logo@2x.png", "broken")] {
            let document = try #require(model.openFile(images.appending(path: name).path))
            #expect(await eventually { document.content != .loading })
            if document.viewKind == .svg { model.setMarkdownMode(.split, of: document) }
            try await render(
                MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
                name: "images-\(picture)-\(theme)")
        }
        await stop(model)
    }

    /// Phase 22 (F40): groups of projects in the user's order, an empty one,
    /// and the name field of a new group.
    @Test(arguments: [false, true])
    func projectGroups(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        defer { NSApp.appearance = nil }
        let model = AppModel()
        await model.loadProjects()
        var ids: [String: ProjectID] = [:]
        for name in ["lumen-shop", "quill-cms", "atlas-billing", "brook-admin", "orbit-docs", "tide-tools", "sandbox"] {
            ids[name] = model.addProject(directory: "/private/tmp/aidesk-snapshots/\(name)").id
        }
        model.projects.setPinned(ids["lumen-shop"]!, true)
        for name in ["quill-cms", "atlas-billing", "brook-admin"] { model.projects.setGroup(ids[name]!, "Clients") }
        for name in ["orbit-docs", "tide-tools"] { model.projects.setGroup(ids[name]!, "Internal") }
        model.projects.createGroup("Studio")
        model.projects.moveGroup("Studio", before: nil)
        model.selectProject(ids["lumen-shop"]!)
        try await render(
            ProjectSidebar(model: model).frame(width: 280, height: 520).background(DesignTokens.islandBackground),
            model: model,
            size: NSSize(width: 280, height: 520), dark: dark, name: "project-groups-\(theme)", chrome: false)
        model.newProjectGroup()
        try await render(
            ProjectSidebar(model: model).frame(width: 280, height: 520).background(DesignTokens.islandBackground),
            model: model,
            size: NSSize(width: 280, height: 520), dark: dark, name: "project-groups-new-\(theme)", chrome: false)
        model.cancelNamingProjectGroup()
    }

    /// Phase 22 (F44, E1): Tab Overview over 11 groups and 42 tabs, seven of
    /// them failed or finished (a restored wait for input would be dropped).
    @Test(arguments: [false, true])
    func tabOverview(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        defer { NSApp.appearance = nil }
        let model = AppModel()
        await model.loadProjects()
        let project = model.addProject(directory: "/private/tmp/aidesk-snapshots/lumen-shop").id
        let groups: [(String, TabGroupColor, [String])] = [
            (
                "API", .blue,
                ["Coupon rounding", "Checkout totals", "API server", "Refund webhook", "Rate limits", "Retries"]
            ),
            ("Docs", .green, ["Release notes", "README pass", "Changelog"]),
            ("Billing", .red, ["Invoice PDF", "Queue", "Tax rules", "Dunning"]),
            ("Search", .yellow, ["Facets", "Index rebuild", "Synonyms"]),
            ("Mobile", .pink, ["Push tokens", "Deep links", "App review", "Crash fix"]),
            ("Infra", .teal, ["Deploy dry run", "Terraform plan", "Backups"]),
            ("Admin", .purple, ["Filters", "Roles", "Audit log", "Exports"]),
            ("QA", .orange, ["Flaky tests", "E2E cart", "Snapshot fix"]),
            ("Design", .grey, ["Tokens", "Icons", "Spacing"]),
            ("Data", .blue, ["Backfill", "Reports", "CSV export"]),
            ("Legacy", .red, ["PHP 8.3", "Shims"]),
        ]
        var byTitle: [String: SessionItem] = [:]
        let providers: [SessionProvider] = [.claude, .codex, .shell]
        var index = 0
        for (name, color, titles) in groups {
            var group: TabGroup.ID?
            for title in titles {
                let item = try #require(
                    model.addRecord(title: title, provider: providers[index % 3], in: project, visibility: .visible))
                index += 1
                byTitle[title] = item
                if let group { model.addTab(item, to: group) } else { group = model.addTabToNewGroup(item) }
            }
            model.renameTabGroup(group!, in: project, to: name)
            model.recolorTabGroup(group!, in: project, to: color)
        }
        for title in ["Scratch", "Notes", "Logs", "Sandbox"] {
            let item = try #require(model.addRecord(title: title, provider: .shell, in: project, visibility: .visible))
            byTitle[title] = item
        }
        model.shell.editingTabGroup = nil
        model.activate(byTitle["Checkout totals"]!)
        let waiting: [(String, AttentionItem.Reason)] = [
            ("Flaky tests", .agentError), ("Push tokens", .agentError), ("Release notes", .agentError),
            ("Filters", .taskCompleted), ("Facets", .taskCompleted), ("Coupon rounding", .taskCompleted),
            ("README pass", .taskCompleted),
        ]
        model.restoreAttention(
            waiting.enumerated().map { offset, entry in
                SavedAttention(
                    session: byTitle[entry.0]!.id, reason: entry.1,
                    since: Date(timeIntervalSinceNow: Double(offset) * 60 - 3600),
                    marked: false)
            })
        model.shell.isWindowOpen = true
        model.shell.isTabOverviewShown = true
        try await render(
            MainWindowView(model: model), model: model, size: NSSize(width: 1280, height: 760), dark: dark,
            name: "tab-overview-\(theme)")
        model.shell.isTabOverviewShown = false
    }

    /// Phase 22 (F43): the Projects and In Work tabs, the stars, and an empty In Work.
    @Test(arguments: [false, true])
    func inWork(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        defer { NSApp.appearance = nil }
        let model = AppModel()
        await model.loadProjects()
        var ids: [String: ProjectID] = [:]
        for name in ["lumen-shop", "quill-cms", "atlas-billing", "orbit-docs", "harbor-api", "sandbox"] {
            ids[name] = model.addProject(directory: "/private/tmp/aidesk-snapshots/\(name)").id
        }
        for name in ["lumen-shop", "quill-cms", "atlas-billing"] { model.projects.setGroup(ids[name]!, "Clients") }
        model.selectProject(ids["lumen-shop"]!)
        func shot(_ name: String) async throws {
            try await render(
                ProjectSidebar(model: model).frame(width: 260, height: 420)
                    .background(DesignTokens.islandBackground), model: model,
                size: NSSize(width: 260, height: 420), dark: dark, name: "\(name)-\(theme)", chrome: false)
        }
        model.projects.showInWork(true)
        try await shot("in-work-empty")
        for name in ["lumen-shop", "harbor-api", "orbit-docs"] { model.projects.setInWork(ids[name]!, true) }
        try await shot("in-work")
        model.projects.showInWork(false)
        try await shot("in-work-projects")
    }

    /// Phase 15 (15.12): the system's small components in every state, next
    /// to their cards in the design system.
    @Test(arguments: [false, true])
    func components(dark: Bool) async throws {
        let theme = dark ? "dark" : "light"
        defer { NSApp.appearance = nil }
        let kinds: [FeedbackKind] = [.info, .warning, .error, .success]
        let gallery = VStack(alignment: .leading, spacing: DesignTokens.space12) {
            SectionHeader(title: "StatusDot")
            HStack(spacing: DesignTokens.space12) {
                ForEach(SessionIndicator.allCases, id: \.self) { indicator in
                    VStack(spacing: DesignTokens.space4) {
                        StatusDot(indicator: indicator)
                        StatusDot(indicator: indicator, isUnread: true)
                        Text(indicator.rawValue).font(DesignTokens.secondaryFont)
                            .foregroundStyle(DesignTokens.textMuted)
                    }
                }
                VStack(spacing: DesignTokens.space4) {
                    ActivityRing()
                    Text("activity").font(DesignTokens.secondaryFont).foregroundStyle(DesignTokens.textMuted)
                }
            }
            SectionHeader(title: "AttentionBadge · Chip", count: 4)
            HStack(spacing: DesignTokens.space8) {
                ForEach(Array(kinds.enumerated()), id: \.offset) { index, kind in
                    AttentionBadge(count: index + 1, kind: kind)
                }
                FeedbackChip(kind: .info, text: "History")
                FeedbackChip(kind: .info, text: "Worktree · fix-cart")
                FeedbackChip(kind: .warning, text: "Editing · unsaved")
            }
            SectionHeader(title: "Banner")
            ForEach(Array(kinds.enumerated()), id: \.offset) { _, kind in
                FeedbackBanner(kind: kind) {
                    Text("A \(String(describing: kind)) banner: what happened and what to do.")
                        .font(DesignTokens.secondaryFont)
                        .foregroundStyle(DesignTokens.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(DesignTokens.space20)
        .frame(width: 720, alignment: .topLeading)
        .background(DesignTokens.islandBackground)
        try await render(
            gallery, model: nil, size: NSSize(width: 720, height: 420), dark: dark, name: "components-\(theme)")
    }
}
