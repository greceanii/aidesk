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
/// The rows are built and searched on another thread: a timeline of
/// `eventLimit` events takes tens of milliseconds.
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
    /// The query the listed rows were searched with: `query` after a pause
    /// in typing (`searchDelay`).
    private(set) var searchedQuery = ""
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
            scheduleSearch()
        }
    }
    /// The selected row; its details show under the list.
    var selection: TimelineEntry.ID?

    @ObservationIgnored private var events: [SessionEvent] = []
    @ObservationIgnored private var notes: [SessionNote] = []
    /// Notes added, edited or deleted before the saved ones were read: the
    /// read may come before their write, so they are applied on top of it.
    @ObservationIgnored private var noteChangesBeforeRead: [NoteChange]? = []
    @ObservationIgnored private var rebuildTask: Task<Void, Never>?
    /// Increased by every build; a build older than the one shown is dropped.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var shownGeneration = 0
    /// The rows the search keeps, all of them, oldest first.
    @ObservationIgnored private var matching: [TimelineEntry] = []
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    /// Increased by every search; a search older than the one shown is dropped.
    @ObservationIgnored private var searchGeneration = 0
    @ObservationIgnored private let format: ActivityTimeFormat

    /// The most events one timeline keeps, the newest: about a week of a busy agent.
    static let eventLimit = 50_000
    static let pageSize = 5000
    static let rebuildDelay = Duration.milliseconds(500)
    /// The pause in typing before the rows are searched.
    static let searchDelay = Duration.milliseconds(150)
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
            let saved = try await store.notes(of: session)
            notes = (noteChangesBeforeRead ?? []).reduce(saved) { $1.applied(to: $0) }
        } catch {
            problem = "The session's log could not be read: \(error)."
        }
        noteChangesBeforeRead = nil
        merge(loaded)
        await rebuildOffMain()
    }

    /// An event the app just logged for this session.
    func received(_ event: SessionEvent) {
        merge([event])
        scheduleRebuild()
    }

    /// A note was added or edited.
    func noteSaved(_ note: SessionNote) {
        apply(.saved(note))
    }

    func noteDeleted(_ id: NoteID) {
        apply(.deleted(id))
    }

    private func apply(_ change: NoteChange) {
        noteChangesBeforeRead?.append(change)
        notes = change.applied(to: notes)
        rebuildTask?.cancel()
        rebuildTask = nil
        Task { await rebuildOffMain() }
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
        await search()
    }

    /// Lists `rowPage` more of the older rows.
    func showEarlierRows() {
        rowLimit += Self.rowPage
        showMatching()
    }

    private func scheduleSearch() {
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: Self.searchDelay)
            guard !Task.isCancelled else { return }
            await self?.search()
        }
    }

    /// Finds the rows of the query, on another thread for a non-empty one.
    private func search() async {
        searchGeneration &+= 1
        let current = searchGeneration
        let (timeline, query) = (timeline, query)
        let found =
            query.contains(where: { !$0.isWhitespace })
            ? await Task.detached(priority: .userInitiated) { timeline.entries(matching: query) }.value
            : timeline.entries
        guard current == searchGeneration else { return }
        matching = found
        searchedQuery = query
        showMatching()
    }

    private func showMatching() {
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
        // Only the newest build may drop the selection: one that started
        // before a note was added and finished first does not have the note.
        if shownGeneration == generation, let selection, timeline.entry(selection) == nil { self.selection = nil }
    }

    var selectedEntry: TimelineEntry? {
        selection.flatMap(timeline.entry)
    }
}

/// A change of the notes the timeline shows.
private enum NoteChange {
    case saved(SessionNote)
    case deleted(NoteID)

    func applied(to notes: [SessionNote]) -> [SessionNote] {
        switch self {
        case .saved(let note):
            guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return notes + [note] }
            var changed = notes
            changed[index] = note
            return changed
        case .deleted(let id):
            return notes.filter { $0.id != id }
        }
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
