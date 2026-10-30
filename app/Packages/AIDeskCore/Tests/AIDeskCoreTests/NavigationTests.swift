import AIDeskCore
import AIDeskTestSupport
import Foundation
import Testing

struct ProjectSectionTests {
    private let ids = SequentialIDSource()
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    private func project(_ name: String, group: String? = nil, pinned: Bool = false, order: Int) -> Project {
        Project(
            id: ids.makeID(), name: name, rootPath: "/p/\(name)", group: group, isFavorite: pinned, sortOrder: order,
            createdAt: date)
    }

    @Test func pinnedThenGroupsByNameThenUngrouped() {
        let radar = project("AI Radar", group: "Clients", pinned: true, order: 3)
        let shop = project("Shop", group: "clients ", order: 1)
        let lab = project("Lab", group: "  ", order: 0)
        let api = project("API", group: "Services", order: 2)
        let blog = project("Blog", group: "Clients", order: 0)
        let sections = ProjectSection.sections(of: [radar, shop, lab, api, blog])
        // Names that differ in case are separate groups, in Finder's order.
        #expect(sections.map(\.title) == ["Pinned", "clients", "Clients", "Services", "Projects"])
        #expect(sections[0].projects == [radar])
        #expect(sections[2].projects == [blog])
        #expect(sections.last?.projects == [lab])
        #expect(
            ProjectSection.sidebarOrder(of: [radar, shop, lab, api, blog]) == [radar, shop, blog, api, lab].map(\.id))
    }

    @Test func aNewProjectIsNamedAfterItsDirectory() {
        #expect(Project.defaultName(forPath: "/Users/someone/Sites/air radar") == "air radar")
        #expect(Project.defaultName(forPath: "/Users/someone/Sites/проект/") == "проект")
        #expect(Project.defaultName(forPath: "/") == "/")
    }
}

struct TabNavigationTests {
    private let ids = SequentialIDSource()

    @Test func neighboursWrapAround() {
        let tabs: [SessionID] = (0..<3).map { _ in ids.makeID() }
        #expect(TabNavigation.neighbour(of: tabs[2], in: tabs, forward: true) == tabs[0])
        #expect(TabNavigation.neighbour(of: tabs[0], in: tabs, forward: false) == tabs[2])
        #expect(TabNavigation.neighbour(of: tabs[1], in: tabs, forward: true) == tabs[2])
        #expect(TabNavigation.neighbour(of: nil, in: tabs, forward: false) == tabs[2])
        #expect(TabNavigation.neighbour(of: nil, in: [], forward: true) == nil)
    }

    @Test func numberedTabsCountFromOne() {
        let tabs: [SessionID] = (0..<24).map { _ in ids.makeID() }
        #expect(TabNavigation.tab(number: 1, in: tabs) == tabs[0])
        #expect(TabNavigation.tab(number: 9, in: tabs) == tabs[8])
        #expect(TabNavigation.tab(number: 3, in: Array(tabs.prefix(2))) == nil)
        #expect(TabNavigation.tab(number: 0, in: tabs) == nil)
    }

    @Test func closingPrefersTheTabOnTheRight() {
        let tabs: [SessionID] = (0..<3).map { _ in ids.makeID() }
        #expect(TabNavigation.successor(closing: tabs[1], in: tabs) == tabs[2])
        #expect(TabNavigation.successor(closing: tabs[2], in: tabs) == tabs[1])
        #expect(TabNavigation.successor(closing: tabs[0], in: [tabs[0]]) == nil)
    }
}

struct SessionSearchTests {
    private let billing = SessionSearchFields(
        title: "Billing", provider: .claude, workingDirectory: "/Users/someone/Sites/airadar", projectName: "AI Radar")
    private let review = SessionSearchFields(
        title: "API réview", provider: .codex, workingDirectory: "/Users/someone/Sites/airadar/.worktrees/review-api",
        projectName: "AI Radar", worktreeName: "review-api")

    @Test func searchesTitleAgentDirectoryWorktreeAndProject() {
        #expect(SessionSearch.matches(billing, query: "bill"))
        #expect(SessionSearch.matches(billing, query: "claude"))
        #expect(SessionSearch.matches(billing, query: "CLAUDE code"))
        #expect(SessionSearch.matches(review, query: "codex review-api"))
        #expect(SessionSearch.matches(review, query: "review"))
        #expect(SessionSearch.matches(billing, query: "radar"))
        #expect(!SessionSearch.matches(billing, query: "codex"))
        #expect(!SessionSearch.matches(billing, query: "billing codex"))
    }

    /// The fields are searched as one text since phase 09: a word still
    /// never matches across two of them.
    @Test func aWordNeverMatchesAcrossTwoFields() {
        let split = SessionSearchFields(title: "Bill", provider: .shell, workingDirectory: "ing", projectName: "x")
        #expect(SessionSearch.matches(split, query: "bill ing"))
        #expect(!SessionSearch.matches(split, query: "billing"))
        #expect(!SessionSearch.matches(billing, query: "billingclaude"))
    }

    @Test func ignoresCaseAndDiacriticsAndAnEmptyQueryMatches() {
        #expect(SessionSearch.matches(review, query: "API REVIEW"))
        #expect(SessionSearch.matches(billing, query: "   "))
        let cyrillic = SessionSearchFields(
            title: "Миграция платежей", provider: .shell, workingDirectory: "/p", projectName: "Проект")
        #expect(SessionSearch.matches(cyrillic, query: "миграция"))
        #expect(SessionSearch.matches(cyrillic, query: "shell"))
    }

    /// The second beta day (F21): a session is found by a part of its own
    /// or its agent's ID, in any case; a short word does not look in the IDs.
    @Test func findsASessionByAPartOfItsIDs() {
        let fields = SessionSearchFields(
            title: "Report", provider: .claude, workingDirectory: "/p", projectName: "x",
            identifiers: ["5D6E2F0A-1B2C-4D3E-8F90-A1B2C3D4E5F6", "cd73e265-bb67-4b82-999f-0582f52baf6e"])
        #expect(SessionSearch.matches(fields, query: "cd73e265-bb67-4b82-999f-0582f52baf6e"))
        #expect(SessionSearch.matches(fields, query: "CD73E265"))
        #expect(SessionSearch.matches(fields, query: "5d6e2f"))
        #expect(SessionSearch.matches(fields, query: "report cd73e2"))
        #expect(!SessionSearch.matches(fields, query: "cd73e"))
        #expect(!SessionSearch.matches(fields, query: "e5"))
        #expect(!SessionSearch.matches(fields, query: "cd73e265-0000"))
    }

    @Test func scopes() {
        #expect(SessionScope.open.includes(.visible))
        #expect(SessionScope.open.includes(.hidden))
        #expect(!SessionScope.open.includes(.archived))
        #expect(SessionScope.history.includes(.archived))
        #expect(!SessionScope.history.includes(.hidden))
        #expect(SessionScope.allCases.allSatisfy { $0 == .history || $0.includes(.visible) })
    }

    /// The popup filters 1000 records on every key press; the target is
    /// p95 ≤ 100 ms (`PERFORMANCE.md`), this checks a generous bound.
    @Test func filteringAThousandRecordsIsFast() {
        let records = (0..<1000).map { number in
            SessionSearchFields(
                title: "Task \(number) payments", provider: number.isMultiple(of: 3) ? .codex : .claude,
                workingDirectory: "/Users/someone/Sites/project-\(number % 50)", projectName: "Project \(number % 50)")
        }
        let clock = ContinuousClock()
        var matched = 0
        let elapsed = clock.measure {
            for query in ["t", "ta", "task 9", "task 99", "codex project-7"] {
                matched += records.filter { SessionSearch.matches($0, query: query) }.count
            }
        }
        #expect(matched > 0)
        #expect(elapsed < .milliseconds(500))
    }
}

struct ActivityTimeFormatTests {
    private var format: ActivityTimeFormat {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Chisinau")!
        return ActivityTimeFormat(calendar: calendar, locale: Locale(identifier: "en_GB"))
    }

    // 2026-10-14 10:16:08 in Chisinau (UTC+3, summer time).
    private let now = Date(timeIntervalSince1970: 1_791_962_168)

    @Test func shortFormNamesTodayAndYesterday() {
        #expect(format.short(now, now: now) == "Today, 10:16")
        #expect(format.short(now.addingTimeInterval(-86_400), now: now) == "Yesterday, 10:16")
        #expect(format.short(now.addingTimeInterval(-6 * 86_400), now: now) == "8 Oct, 10:16")
        #expect(format.short(now.addingTimeInterval(-365 * 86_400), now: now) == "14 Oct 2025, 10:16")
    }

    @Test func fullFormHasSecondsAndTheZone() {
        #expect(format.full(now) == "14 October 2026 at 10:16:08 GMT+3")
        // After the change to winter time the same zone shows GMT+2.
        #expect(format.full(Date(timeIntervalSince1970: 1_800_000_000)) == "15 January 2027 at 10:00:00 GMT+2")
    }
}
