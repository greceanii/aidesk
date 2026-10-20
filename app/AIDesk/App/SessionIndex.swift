import AIDeskCore

/// The sessions by ID and by project, kept with `AppModel.sessions` (phase
/// 09). With 1000 saved sessions, finding a project's tabs by filtering
/// every session took a far tab switch to 175–215 ms: each view that asked
/// (the tab row, its arrows, the menus) read every session again, and
/// SwiftUI watched each of them. A session never changes its project.
@MainActor
struct SessionIndex {
    private(set) var byID: [SessionID: SessionItem] = [:]
    /// Each project's sessions in creation order.
    private(set) var byProject: [ProjectID: [SessionItem]] = [:]

    init(_ sessions: [SessionItem] = []) {
        for item in sessions { add(item) }
    }

    mutating func add(_ item: SessionItem) {
        byID[item.id] = item
        byProject[item.projectID, default: []].append(item)
    }

    /// Follows a change of the list: one session appended is added, any
    /// other change rebuilds the index.
    mutating func update(from old: [SessionItem], to new: [SessionItem]) {
        if new.count == old.count + 1, let last = new.last, old.last === new.dropLast().last {
            add(last)
        } else {
            self = SessionIndex(new)
        }
    }
}
