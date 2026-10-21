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

    mutating func add(_ item: SessionItem) {
        byID[item.id] = item
        byProject[item.projectID, default: []].append(item)
    }

    mutating func remove(_ item: SessionItem) {
        byID[item.id] = nil
        byProject[item.projectID]?.removeAll { $0 === item }
        if byProject[item.projectID]?.isEmpty == true { byProject[item.projectID] = nil }
    }
}
