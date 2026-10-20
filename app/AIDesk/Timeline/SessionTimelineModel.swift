import AIDeskCore
import Foundation
import Observation

/// The timeline of the session the side panel's Timeline tab shows (phase
/// 08, 08.1): its saved event log and notes, read once when the tab shows
/// it, then followed as the log grows. It exists only while the tab shows
/// it (`AppModel.showTimeline`): hidden sessions and closed projects have
/// none, so they cost nothing.
///
/// New events are applied together at most every `rebuildDelay`: a busy
/// agent's reports do not rebuild a timeline of thousands of rows each time.
@MainActor
@Observable
final class SessionTimelineModel {
    let session: SessionID
    private(set) var timeline: SessionTimeline = .empty
    /// The rows the search keeps, grouped by day in the display zone: the
    /// newest `rowLimit` of them. A list of thousands of rows is slow to
    /// build and to update in SwiftUI (phase 08 perf-timeline: 0.5 s to open
    /// 5000), so older rows are added on request (`showEarlierRows`).
    private(set) var days: [TimelineDay] = []
    /// The rows the search keeps, all of them.
    private(set) var shownCount = 0
    /// Rows the search keeps that are older than the ones listed.
    private(set) var earlierCount = 0
    private(set) var rowLimit = SessionTimelineModel.rowPage
    /// How long the last build of the rows took (perf-timeline).
    @ObservationIgnored private(set) var lastBuild: Duration = .zero
    private(set) var isLoading = true
    /// The log could not be read: what the panel says.
    private(set) var problem: String?
    /// The log has more events than the timeline keeps (`eventLimit`): the
    /// oldest are left out.
    private(set) var isTruncated = false
    var query = "" {
        didSet {
            guard oldValue != query else { return }
            rowLimit = Self.rowPage
            applyQuery()
        }
    }
    /// The selected row; its details show under the list.
    var selection: TimelineEntry.ID?

    @ObservationIgnored private var events: [SessionEvent] = []
    @ObservationIgnored private var notes: [SessionNote] = []
    @ObservationIgnored private var rebuildTask: Task<Void, Never>?
    /// Increased by every build; a build older than the one shown is dropped.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var shownGeneration = 0
    @ObservationIgnored private let format: ActivityTimeFormat

    /// The most events one timeline keeps, the newest: about a week of a busy agent.
    static let eventLimit = 50_000
    static let pageSize = 5000
    static let rebuildDelay = Duration.milliseconds(500)
    static let rowPage = 200

    init(session: SessionID, format: ActivityTimeFormat = ActivityTimeFormat()) {
        self.session = session
        self.format = format
    }

    // MARK: Loading

    /// Reads the saved log and the notes, in pages, off the main actor
    /// (the store's own queue). Events logged meanwhile arrive through
    /// `received` and are merged by their sequence.
    func load(from store: any SessionStore) async {
        isLoading = true
        defer { isLoading = false }
        var loaded: [SessionEvent] = []
        do {
            var after: Int64?
            var dropped = 0
            while true {
                let page = try await store.events(of: session, after: after, limit: Self.pageSize)
                loaded += page
                // The newest are kept: an older part goes once the limit is passed.
                if loaded.count > Self.eventLimit {
                    dropped += loaded.count - Self.eventLimit
                    loaded.removeFirst(loaded.count - Self.eventLimit)
                }
                guard page.count == Self.pageSize, let last = page.last else { break }
                after = last.sequence
            }
            isTruncated = dropped > 0
            notes = try await store.notes(of: session)
        } catch {
            problem = "The session's log could not be read: \(error)."
        }
        merge(loaded)
        await rebuildOffMain()
    }

    /// An event the app just logged for this session.
    func received(_ event: SessionEvent) {
        merge([event])
        scheduleRebuild()
    }

    /// The notes changed (added, edited, deleted).
    func notesChanged(_ notes: [SessionNote]) {
        self.notes = notes
        rebuild()
    }

    var currentNotes: [SessionNote] { notes }

    private func merge(_ new: [SessionEvent]) {
        guard !new.isEmpty else { return }
        if let last = events.last, new.allSatisfy({ $0.sequence > last.sequence }) {
            events += new.sorted { $0.sequence < $1.sequence }
            return
        }
        var bySequence = Dictionary(events.map { ($0.sequence, $0) }, uniquingKeysWith: { first, _ in first })
        for event in new { bySequence[event.sequence] = event }
        events = bySequence.values.sorted { $0.sequence < $1.sequence }
    }

    private func scheduleRebuild() {
        // Also while the log is read: an event that arrives after the read's
        // build took its copy is then shown too.
        guard rebuildTask == nil else { return }
        rebuildTask = Task { [weak self] in
            try? await Task.sleep(for: Self.rebuildDelay)
            guard !Task.isCancelled else { return }
            self?.rebuildTask = nil
            await self?.rebuildOffMain()
        }
    }

    /// Builds the rows again from the log (`SessionTimeline.build`).
    func rebuild() {
        rebuildTask?.cancel()
        rebuildTask = nil
        generation &+= 1
        shownGeneration = generation
        let start = ContinuousClock.now
        timeline = SessionTimeline.build(events: events, notes: notes)
        lastBuild = ContinuousClock.now - start
        applyQuery()
    }

    /// Builds the rows on another thread (tens of thousands of events take
    /// tens of milliseconds), then shows them, unless a newer build is
    /// already shown. A newer build that has not finished does not drop this
    /// one: the rows never stay empty while it runs.
    func rebuildOffMain() async {
        generation &+= 1
        let current = generation
        let (events, notes) = (events, notes)
        let start = ContinuousClock.now
        let built = await Task.detached(priority: .userInitiated) {
            SessionTimeline.build(events: events, notes: notes)
        }.value
        guard current > shownGeneration else { return }
        shownGeneration = current
        lastBuild = ContinuousClock.now - start
        timeline = built
        applyQuery()
    }

    /// Lists `rowPage` more of the older rows.
    func showEarlierRows() {
        rowLimit += Self.rowPage
        applyQuery()
    }

    private func applyQuery() {
        let matching = timeline.entries(matching: query)
        shownCount = matching.count
        earlierCount = max(0, matching.count - rowLimit)
        let entries = matching.suffix(rowLimit)
        var grouped: [TimelineDay] = []
        for entry in entries {
            let day = format.startOfDay(entry.date)
            if grouped.last?.day == day {
                grouped[grouped.count - 1].entries.append(entry)
            } else {
                grouped.append(TimelineDay(day: day, entries: [entry]))
            }
        }
        days = grouped
        if let selection, timeline.entry(selection) == nil { self.selection = nil }
    }

    var selectedEntry: TimelineEntry? {
        selection.flatMap(timeline.entry)
    }
}

/// The rows of one day of the timeline, in the display time zone. A clock
/// set back can make a day appear twice: the rows keep the log's order.
struct TimelineDay: Identifiable, Hashable {
    let day: Date
    var entries: [TimelineEntry]

    var id: String { "\(day.timeIntervalSince1970)-\(entries.first.map { "\($0.id)" } ?? "")" }
}

/// A session's history opened at a moment of its timeline (phase 08, 08.7):
/// the read-only recording of an ended run, which may be an earlier run
/// than the session's newest, at the page that ends with that moment.
struct HistoryFocus: Equatable {
    let run: Run
    /// The selected event's time; nil shows the newest page.
    let moment: Date?
    /// The row that asked for it.
    let entry: TimelineEntry.ID?
}
