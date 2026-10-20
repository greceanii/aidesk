import AIDeskCore
import Foundation
import Observation

/// "Find File" in one workspace (06.2, Cmd+P).
///
/// The index of file names is built when the user first types, off the main
/// thread, and dropped when the watcher reports a change; nothing is indexed
/// in the background or for another workspace (A14). Each query runs off the
/// main thread too; a newer one cancels the older.
@MainActor
@Observable
final class FileSearch {
    enum IndexState: Equatable {
        case none
        case building
        case ready(files: Int, isComplete: Bool, unreadable: Int)
        case failed(String)
    }

    let root: String
    var query = "" {
        didSet {
            if query != oldValue { search() }
        }
    }
    private(set) var results: [FileSearchIndex.Match] = []
    /// The query the results are for (the measurements wait for it).
    private(set) var resultsQuery = ""
    private(set) var indexState: IndexState = .none
    /// Indexes built, for the tests: one per search after a change, never more.
    private(set) var indexesBuilt = 0
    @ObservationIgnored private var index: FileSearchIndex?
    @ObservationIgnored private var building: Task<FileSearchIndex?, Never>?
    @ObservationIgnored private var searching: Task<Void, Never>?

    init(root: String) {
        self.root = root
    }

    /// The files changed: the next search builds the index again.
    func markStale() {
        index = nil
        building?.cancel()
        building = nil
        if !query.isEmpty {
            indexState = .none
            search()
        } else {
            indexState = .none
        }
    }

    /// Stops what runs (the workspace is no longer shown). An index that was
    /// not built yet is built again by the next search.
    func cancel() {
        building?.cancel()
        building = nil
        searching?.cancel()
        if indexState == .building { indexState = .none }
    }

    private func search() {
        searching?.cancel()
        let text = query
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else {
            results = []
            resultsQuery = text
            return
        }
        searching = Task {
            // A short pause: typing several letters runs one search.
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled, let index = await currentIndex() else { return }
            let matches = await Task.detached(priority: .userInitiated) { index.search(text) }.value
            guard !Task.isCancelled, text == query else { return }
            results = matches
            resultsQuery = text
        }
    }

    /// The index, built once per change of the files.
    private func currentIndex() async -> FileSearchIndex? {
        if let index { return index }
        if let building { return await building.value }
        indexState = .building
        indexesBuilt += 1
        let root = root
        let task = Task.detached(priority: .userInitiated) { () -> Result<FileSearchIndex, FileProblem> in
            do throws(FileProblem) {
                return .success(try FileSearchIndex.build(root: root, isCancelled: { Task.isCancelled }))
            } catch {
                return .failure(error)
            }
        }
        let building = Task { () -> FileSearchIndex? in
            switch await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() }) {
            case .success(let index): return index
            case .failure(let problem):
                if !Task.isCancelled { indexState = .failed(problem.description) }
                return nil
            }
        }
        self.building = building
        let built = await building.value
        // A failed build is forgotten too: the next search tries again.
        if self.building == building {
            self.building = nil
            if let built {
                index = built
                indexState = .ready(
                    files: built.paths.count, isComplete: built.isComplete, unreadable: built.unreadableDirectories)
            }
        }
        return built
    }
}
