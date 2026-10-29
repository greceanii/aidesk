import AIDeskCore
import Foundation
import Testing

@testable import AIDesk

/// Projects, tabs, the popup's lists and the split as the model keeps them
/// (03.2–03.9). Records without runs stand in for sessions where no process
/// is needed; the tests with fixture runs check that navigation never
/// touches a process.
@MainActor
@Suite(.serialized)
struct NavigationTests {
    private func model(projects names: [String] = ["Alpha", "Beta"]) -> (AppModel, [ProjectID]) {
        let model = AppModel()
        let ids = names.map { model.projects.add(directory: "/private/tmp/aidesk-navigation/\($0)").id }
        model.selectProject(ids[0])
        return (model, ids)
    }

    private func tabs(_ model: AppModel, _ count: Int, in project: ProjectID) -> [SessionItem] {
        (1...count).compactMap {
            model.addRecord(title: "Task \($0)", provider: .claude, in: project, visibility: .visible)
        }
    }

    @Test func tabsBelongToTheirProjectAndHotkeysPickThem() {
        let (model, projects) = model()
        let alpha = tabs(model, 24, in: projects[0])
        _ = tabs(model, 3, in: projects[1])
        #expect(model.tabs(of: projects[0]).count == 24)
        #expect(model.tabs(of: projects[1]).count == 3)

        model.activateTab(number: 9)
        #expect(model.activeSession === alpha[8])
        model.activateNeighbourTab(forward: true)
        #expect(model.activeSession === alpha[9])
        model.activateTab(number: 1)
        model.activateNeighbourTab(forward: false)
        #expect(model.activeSession === alpha[23], "previous from the first tab wraps to the last")
    }

    /// 03.3: a session chosen in the popup, even with a closed tab or
    /// archived, becomes the active, visible tab of its project.
    @Test func choosingADistantSessionMakesItTheActiveTab() {
        let (model, projects) = model()
        let alpha = tabs(model, 24, in: projects[0])
        model.activate(alpha[0])
        model.closeTab(alpha[19])
        #expect(!model.tabs(of: projects[0]).contains { $0 === alpha[19] })

        model.selectProject(projects[1])
        model.activate(alpha[19])
        #expect(model.selectedProjectID == projects[0])
        #expect(model.activeSession === alpha[19])
        #expect(alpha[19].hasTab)
        #expect(model.tabs(of: projects[0]).map(\.id) == alpha.map(\.id), "the tab is back in its place")
    }

    /// 03.7: each project remembers its own active session.
    @Test func eachProjectRemembersItsActiveSession() {
        let (model, projects) = model()
        let alpha = tabs(model, 5, in: projects[0])
        let beta = tabs(model, 5, in: projects[1])
        model.activate(alpha[3])
        model.activate(beta[1])
        #expect(model.selectedProjectID == projects[1])
        model.selectProject(projects[0])
        #expect(model.activeSession === alpha[3])
        model.selectNeighbourProject(forward: true)
        #expect(model.activeSession === beta[1])
        model.selectNeighbourProject(forward: true)
        #expect(model.selectedProjectID == projects[0], "next project wraps around")
    }

    @Test func closingTheActiveTabShowsTheOneToItsRight() {
        let (model, projects) = model()
        let alpha = tabs(model, 3, in: projects[0])
        model.activate(alpha[1])
        model.closeTab(alpha[1])
        #expect(alpha[1].visibility == .hidden)
        #expect(model.activeSession === alpha[2])
        model.closeTab(alpha[2])
        #expect(model.activeSession === alpha[0])
        model.closeTab(alpha[0])
        #expect(model.activeSession == nil)
        #expect(model.sessions(of: projects[0]).count == 3, "closed tabs stay sessions")
    }

    /// The popup's filters: Open has the tabs and the closed tabs, History
    /// the archived sessions (`UX.md`, "Closing, archiving, stopping").
    @Test func archivedSessionsMoveToHistory() {
        let (model, projects) = model()
        let alpha = tabs(model, 3, in: projects[0])
        model.closeTab(alpha[0])
        #expect(model.archive(alpha[1]))
        let visibility = model.sessions(of: projects[0]).map(\.visibility)
        #expect(visibility.filter(SessionScope.open.includes).count == 2)
        #expect(visibility.filter(SessionScope.history.includes).count == 1)
        #expect(visibility.filter(SessionScope.all.includes).count == 3)
        #expect(alpha[1].session.archivedAt != nil)
    }

    /// 03.9: a session is in one pane at most; the split picks another tab,
    /// swaps when the main pane takes the second pane's session, and the
    /// main pane is never empty while the second shows something.
    @Test func theSplitNeverShowsOneSessionTwice() {
        let (model, projects) = model()
        let alpha = tabs(model, 3, in: projects[0])
        model.activate(alpha[0])
        model.openSplit()
        #expect(model.isSplitOpen)
        #expect(model.secondarySession === alpha[1])

        model.activate(alpha[1])
        #expect(model.activeSession === alpha[1])
        #expect(model.secondarySession === alpha[0], "the panes swapped")

        model.showInSecondPane(alpha[1])
        #expect(model.secondarySession === alpha[1])
        #expect(model.activeSession === alpha[2])

        model.closeTab(model.activeSession!)
        #expect(model.activeSession != nil)
        #expect(model.activeSession !== model.secondarySession)

        model.selectProject(projects[1])
        #expect(!model.isSplitOpen, "the split belongs to its project")
        model.selectProject(projects[0])
        #expect(model.isSplitOpen)
        model.closeSplit()
        #expect(!model.isSplitOpen)
        #expect(model.secondarySession == nil)
    }

    @Test func aSplitWithoutAnotherSessionStartsNothing() {
        let (model, projects) = model()
        let only = tabs(model, 1, in: projects[0])[0]
        model.activate(only)
        model.openSplit()
        #expect(model.isSplitOpen)
        #expect(model.secondarySession == nil)
        #expect(model.sessions.count == 1)
        #expect(model.runsStarted == 0)
    }

    @Test func renamingKeepsTheNameAgainstTerminalTitles() {
        let (model, projects) = model()
        let item = tabs(model, 1, in: projects[0])[0]
        item.observeTerminalTitle("✳ Fix the tests")
        // Claude Code's progress mark is not part of the name (phase 04, Q14).
        #expect(item.title == "Fix the tests")
        model.rename(item, to: "  Billing  ")
        item.observeTerminalTitle("✳ Something else")
        #expect(item.title == "Billing")
        model.rename(item, to: "   ")
        #expect(item.title == "Billing", "a blank name is ignored")
    }

    /// A closed split's second session is an ordinary tab: closing the main
    /// one shows its neighbour, and the split opened again does not show
    /// that session twice (03.9).
    @Test func afterTheSplitClosedTheNextTabIsTheNeighbour() {
        let (model, projects) = model()
        let alpha = tabs(model, 3, in: projects[0])
        model.activate(alpha[0])
        model.openSplit()
        #expect(model.secondarySession === alpha[1])
        model.closeSplit()

        model.closeTab(alpha[0])
        #expect(model.activeSession === alpha[1])
        model.openSplit()
        #expect(model.activeSession === alpha[1])
        #expect(model.secondarySession === alpha[2])
    }

    /// Closing the session of the focused second pane gives the focus to
    /// the main pane, so Cmd+J and the menu commands reach a terminal.
    @Test func closingTheFocusedSecondPaneFocusesTheMainOne() {
        let (model, projects) = model()
        let alpha = tabs(model, 3, in: projects[0])
        model.activate(alpha[0])
        model.showInSecondPane(alpha[1])
        #expect(model.shell.focusedPane == .secondary)
        let requests = model.shell.terminalFocusRequest

        model.closeTab(alpha[1])
        #expect(model.isSplitOpen)
        #expect(model.secondarySession == nil)
        #expect(model.shell.focusedPane == .primary)
        #expect(model.shell.terminalFocusRequest > requests)
        #expect(model.currentSession === alpha[0])
    }

    /// "All N" belongs to its project: selecting another one closes it, so
    /// it does not open again by itself on the way back. Cmd+K stays open
    /// and goes with the sidebar it is anchored in; a closed window closes
    /// either.
    @Test func theSessionPopupClosesWithItsPlace() {
        let (model, projects) = model()
        model.shell.toggleSessionList(.project(projects[0]))
        model.selectNeighbourProject(forward: true)
        #expect(model.shell.sessionList == nil)
        model.selectProject(projects[0])
        #expect(model.shell.sessionList == nil)

        model.shell.toggleSessionList(.everything)
        model.selectProject(projects[1])
        #expect(model.shell.sessionList == .everything)
        model.shell.isSidebarVisible = false
        #expect(model.shell.sessionList == nil)

        model.shell.isSidebarVisible = true
        model.shell.isWindowOpen = true
        model.shell.toggleSessionList(.everything)
        model.shell.isWindowOpen = false
        #expect(model.shell.sessionList == nil)
    }
}

/// The same navigation with real fixture runs: it must not start, stop or
/// restart anything, and the unfinished input survives (03.7, 03.8, A04).
@MainActor
@Suite(.serialized)
struct NavigationWithRunsTests {
    /// Runs `body` with a new model and stops its runs afterwards, also when
    /// the test failed.
    private func withModel(_ body: (AppModel) async throws -> Void) async throws {
        let model = AppModel()
        let stopAll = { await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1)))) }
        do {
            try await body(model)
        } catch {
            await stopAll()
            throw error
        }
        await stopAll()
    }

    @Test func projectAToBToAKeepsRunsAndTheUnfinishedInput() async throws {
        try await withModel { model in
            let alpha = model.addProject(directory: NSTemporaryDirectory()).id
            let beta = model.projects.add(directory: "/private/tmp").id
            let shellA = try model.addResolvedSession(title: "A", in: alpha) { FixtureLaunch.interactiveShell(run: $0) }
            let shellB = try model.addResolvedSession(title: "B", in: beta) { FixtureLaunch.interactiveShell(run: $0) }
            let window = TestWindow()
            defer { window.close() }

            let terminalA = try #require(model.runtime.terminal(for: shellA.run))
            model.activate(shellA)
            window.show(terminalA)
            #expect(await eventually { terminalA.text.contains("%") || terminalA.text.contains("#") })
            model.runtime.write(Array("echo kept-input".utf8), to: shellA.run)
            #expect(await eventually { terminalA.text.contains("echo kept-input") })
            let leaderA = shellA.lifecycle.leader
            let runs = model.runsStarted

            for _ in 0..<10 {
                model.activate(shellB)
                window.show(try #require(model.runtime.terminal(for: shellB.run)))
                model.selectProject(alpha)
                #expect(model.activeSession === shellA)
                window.show(try #require(model.runtime.terminal(for: shellA.run)))
            }
            #expect(model.runsStarted == runs, "no run was started by switching")
            #expect(model.runtime.liveRuns.count == 2)
            #expect(model.runtime.terminal(for: shellA.run) === terminalA, "the same terminal, not a new one")
            #expect(shellA.lifecycle.leader == leaderA)
            #expect(terminalA.lines.last { !$0.isEmpty }?.hasSuffix("echo kept-input") == true)

            model.runtime.write(Array("\r".utf8), to: shellA.run)
            #expect(await eventually { terminalA.lines.contains("kept-input") })
        }
    }

    /// Cmd+W hides the tab; the process keeps running and the session is
    /// listed under "Open". Archive refuses a live session; Stop and Archive
    /// stops it, then archives it.
    @Test func closeArchiveAndStopFollowThePolicy() async throws {
        try await withModel { model in
            let project = model.addProject(directory: NSTemporaryDirectory()).id
            let item = try model.addResolvedSession(title: "silent", in: project) {
                FixtureLaunch.zsh("silent.sh", run: $0)
            }
            model.activate(item)

            model.closeTab(item)
            #expect(item.visibility == .hidden)
            #expect(item.isLive)
            #expect(model.runtime.liveRuns == [item.run])
            #expect(SessionScope.open.includes(item.visibility))

            #expect(!model.archive(item), "a live session is not archived")
            #expect(item.visibility == .hidden)

            model.stopAndArchive(item)
            #expect(await eventually { item.visibility == .archived })
            #expect(!item.isLive)
            #expect(model.runtime.liveRuns.isEmpty)
            #expect(model.delete(item))
            #expect(model.sessions.isEmpty)
        }
    }

    /// The tab's close button and Cmd+W (F6): a live session asks and stays
    /// until the user agrees; then it is stopped and moved to History. A
    /// finished one goes to History without a question.
    @Test func closingASessionAsksWhileItRunsAndMovesItToHistory() async throws {
        try await withModel { model in
            let project = model.addProject(directory: NSTemporaryDirectory()).id
            let item = try model.addResolvedSession(title: "silent", in: project) {
                FixtureLaunch.zsh("silent.sh", run: $0)
            }
            model.activate(item)

            model.closeSession(item)
            #expect(model.shell.closingLive === item, "a live session is closed only after the question")
            #expect(item.hasTab)
            #expect(item.isLive)

            model.shell.closingLive = nil
            model.stopAndArchive(item)
            #expect(await eventually { item.visibility == .archived })
            #expect(!item.isLive)
            #expect(!item.hasTab)
            #expect(SessionScope.history.includes(item.visibility))

            model.activate(item)
            #expect(item.hasTab, "chosen from History it gets its tab back")
            model.closeSession(item)
            #expect(model.shell.closingLive == nil, "a finished session is closed without a question")
            #expect(item.visibility == .archived)
        }
    }

    @Test func aProjectWithALiveSessionIsNotRemoved() async throws {
        try await withModel { model in
            let project = model.addProject(directory: NSTemporaryDirectory()).id
            let item = try model.addResolvedSession(title: "silent", in: project) {
                FixtureLaunch.zsh("silent.sh", run: $0)
            }
            #expect(!model.removeProject(project))
            #expect(model.projects.project(project) != nil)
            await model.stopAll(mode: .forced(.init(terminateGrace: .seconds(1), killGrace: .seconds(1))))
            #expect(await eventually { !item.isLive })
            #expect(model.removeProject(project))
            #expect(model.projects.projects.isEmpty)
            #expect(model.sessions.isEmpty)
            #expect(model.selectedProjectID == nil)
            #expect(FileManager.default.fileExists(atPath: NSTemporaryDirectory()), "the folder stays")
        }
    }

    /// The runtime decides what can be deleted: while it holds a live run
    /// that the session's copy of the state does not show yet, the project
    /// and every session of it stay.
    @Test func aProjectStaysWhileTheRuntimeHoldsItsRun() async throws {
        try await withModel { model in
            let project = model.addProject(directory: NSTemporaryDirectory()).id
            let item = try model.addResolvedSession(title: "silent", in: project) {
                FixtureLaunch.zsh("silent.sh", run: $0)
            }
            // The copy lags: "not started", while the runtime runs it.
            item.lifecycle = RunLifecycle()
            #expect(!item.isLive)
            #expect(!model.removeProject(project))
            #expect(model.projects.project(project) != nil)
            #expect(model.sessions.contains { $0 === item })
            #expect(model.runtime.liveRuns == [item.run])
        }
    }
}
