import AIDeskCore
import AIDeskStore
import Foundation
import Testing

@testable import AIDesk

/// Hide Until… on an injected clock (phase 16, F10): the timer sleeps until
/// the next return and is never polled; the time is checked at launch, after
/// sleep and by the timer; only the row hides.
@MainActor
@Suite(.serialized)
struct HideUntilAppTests {
    /// Remembers the one sleep asked for; a test fires it.
    final class ManualTimer: HideUntilTimer {
        var delays: [TimeInterval] = []
        var fire: (@MainActor () -> Void)?

        func schedule(after delay: TimeInterval, _ fire: @escaping @MainActor () -> Void) {
            delays.append(delay)
            self.fire = fire
        }

        func cancel() {
            fire = nil
        }
    }

    private let clock = TestClock()

    private func launch(_ url: URL) throws -> (AppModel, ManualTimer) {
        let model = AppModel(store: try SQLiteSessionStore(url: url), time: clock)
        let timer = ManualTimer()
        model.hideUntilTimer = timer
        return (model, timer)
    }

    private func temporaryDatabase() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "aidesk-tests-\(UUID())-hide/metadata.sqlite")
    }

    @Test func theTimerSleepsUntilTheNearestReturnAndNoLonger() async throws {
        let url = temporaryDatabase()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let (model, timer) = try launch(url)
        await model.loadProjects()
        let later = model.addProject(directory: "/private/tmp/aidesk-hide/later").id
        let sooner = model.addProject(directory: "/private/tmp/aidesk-hide/sooner").id
        let now = clock.now().wall
        model.hide(later, until: now.addingTimeInterval(3600))
        model.hide(sooner, until: now.addingTimeInterval(1800))
        #expect(timer.delays.suffix(2) == [3600, 1800])
        let scheduled = timer.delays.count

        clock.advance(by: .seconds(1800))
        timer.fire?()
        #expect(!model.sidebarVisibility.isHidden(sooner))
        #expect(model.sidebarVisibility.isHidden(later))
        #expect(timer.delays.count == scheduled + 1, "one new sleep, for the other project")
        #expect(timer.delays.last == 1800)

        clock.advance(by: .seconds(1800))
        timer.fire?()
        #expect(model.sidebarVisibility.hiddenProjects.isEmpty)
        #expect(timer.fire == nil, "nothing to wait for: no timer at all")
        await model.persistence.flush()
    }

    /// A timer woken early (it never is by more than its tolerance) does not show anything before time.
    @Test func aCheckBeforeTheMomentChangesNothing() async throws {
        let url = temporaryDatabase()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let (model, timer) = try launch(url)
        await model.loadProjects()
        let project = model.addProject(directory: "/private/tmp/aidesk-hide/early").id
        model.hide(project, until: clock.now().wall.addingTimeInterval(600))
        clock.advance(by: .seconds(100))
        model.checkHiddenUntil()
        #expect(model.sidebarVisibility.isHidden(project))
        #expect(timer.delays.last == 500)
        await model.persistence.flush()
    }

    /// Asleep past the moment: the row is back at the wake. The user setting
    /// the clock forward is the same check.
    @Test func aReturnMissedInSleepHappensAtWake() async throws {
        let url = temporaryDatabase()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let (model, _) = try launch(url)
        await model.loadProjects()
        let project = model.addProject(directory: "/private/tmp/aidesk-hide/sleep").id
        model.hide(project, until: clock.now().wall.addingTimeInterval(600))
        clock.setWallClock(clock.now().wall.addingTimeInterval(7200))
        model.systemDidWake()
        #expect(!model.sidebarVisibility.isHidden(project))
        await model.persistence.flush()
    }

    @Test func theMomentSurvivesARestartAndAPassedOneReturnsAtLaunch() async throws {
        let url = temporaryDatabase()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let (first, _) = try launch(url)
        await first.loadProjects()
        let soon = first.addProject(directory: "/private/tmp/aidesk-hide/soon").id
        let far = first.addProject(directory: "/private/tmp/aidesk-hide/far").id
        let moment = clock.now().wall.addingTimeInterval(600)
        first.hide(soon, until: moment)
        first.hide(far, until: moment.addingTimeInterval(86400))
        await first.projects.flush()
        await first.persistence.flush()

        let (second, timer) = try launch(url)
        await second.loadProjects()
        #expect(
            second.sidebarVisibility.hiddenUntil.keys.sorted { "\($0)" < "\($1)" }
                == [soon, far].sorted { "\($0)" < "\($1)" })
        #expect(timer.delays.last == 600)
        await second.persistence.flush()

        clock.advance(by: .seconds(3600))
        let (third, thirdTimer) = try launch(url)
        await third.loadProjects()
        #expect(!third.sidebarVisibility.isHidden(soon), "its moment passed while the app was closed")
        #expect(third.sidebarVisibility.isHidden(far))
        #expect(abs((thirdTimer.delays.last ?? 0) - (86400 + 600 - 3600)) < 0.001)
        await third.persistence.flush()
    }

    /// The user's decision: only the row hides. The attention queue and the
    /// sessions are the same, and a project shown again has its tabs.
    @Test func aHiddenProjectStillReachesTheUser() async throws {
        let url = temporaryDatabase()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let (model, timer) = try launch(url)
        await model.loadProjects()
        let project = model.addProject(directory: "/private/tmp/aidesk-hide/waiting").id
        let other = model.addProject(directory: "/private/tmp/aidesk-hide/other").id
        let item = try #require(model.addRecord(title: "Waiting", provider: .claude, in: project, visibility: .visible))
        model.selectProject(other)
        model.markUnread(item)
        let before = model.attention.items
        #expect(!before.isEmpty)

        model.hide(project, until: clock.now().wall.addingTimeInterval(600))
        #expect(model.attention.items == before)
        #expect(model.tabs(of: project).map(\.id) == [item.id])

        clock.advance(by: .seconds(600))
        timer.fire?()
        #expect(!model.sidebarVisibility.isHidden(project))
        #expect(model.tabs(of: project).map(\.id) == [item.id])
        await model.persistence.flush()
    }

    @Test func hideProjectAndShowNowTakeTheMomentAway() async throws {
        let url = temporaryDatabase()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let (model, timer) = try launch(url)
        await model.loadProjects()
        let project = model.addProject(directory: "/private/tmp/aidesk-hide/change").id
        model.hide(project, until: clock.now().wall.addingTimeInterval(600))
        model.setHidden(project, true)
        #expect(model.sidebarVisibility.hiddenUntil[project] == nil)
        #expect(model.sidebarVisibility.isHidden(project))
        #expect(timer.fire == nil)
        model.hide(project, until: clock.now().wall.addingTimeInterval(600))
        #expect(!model.sidebarVisibility.alwaysHiddenProjects.contains(project))
        model.setHidden(project, false)
        #expect(!model.sidebarVisibility.isHidden(project))
        #expect(timer.fire == nil)
        await model.persistence.flush()
    }
}
