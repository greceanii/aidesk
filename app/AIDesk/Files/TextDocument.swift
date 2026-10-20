import AIDeskCore
import AIDeskSyntax
import AppKit
import Observation

/// One open file (06.3–06.7, 06.10, 06.11).
///
/// The buffer (`storage`) belongs to the document, not to a view: it stays
/// with its key — the workspace and the canonical path — while the window
/// shows another session or project, until it is saved, reverted or closed
/// (06.6). A document opens read-only; editing is a separate choice (06.3).
/// Saving writes the bytes in the file's own encoding and line endings,
/// atomically, and only over the version that was read (06.4, 06.5).
@MainActor
@Observable
final class TextDocument: Identifiable {
    enum Content: Equatable {
        case loading
        case text
        /// A NUL byte near the start: not shown (06.7).
        case binary
        /// The file could not be read when it was opened (06.10).
        case failed(String)
    }

    /// The file on disk against the version the buffer is based on.
    enum DiskState: Equatable {
        case inSync
        /// Another program changed the file; saving would overwrite that change.
        case changed
        case deleted
    }

    enum Highlight: Equatable {
        /// Not a highlighted language, or why the text is plain.
        case plain(String?)
        case parsing
        case ready
    }

    let key: DocumentKey
    /// The path the document was opened from, under its workspace's folder.
    let openedPath: String
    /// The workspace's folder (canonical).
    let root: String
    let fileName: String
    let language: SyntaxLanguage?
    let storage = NSTextStorage()
    let undoManager = UndoManager()
    private(set) var content: Content = .loading
    private(set) var format: TextFileFormat?
    /// Only the start of a large file was read (06.7).
    private(set) var isTruncated = false
    private(set) var fileSize: Int64 = 0
    var isEditing = false
    private(set) var isDirty = false
    private(set) var diskState: DiskState = .inSync
    /// The last save problem, shown above the text until the next save.
    var problem: String?
    private(set) var highlight: Highlight = .plain(nil)
    /// Changes when new spans can be asked for (a parse finished).
    private(set) var highlightRevision = 0
    /// Changes with every edit of the text.
    private(set) var textGeneration = 0
    private(set) var savedAt: Date?
    /// Line starts, for the line numbers.
    private(set) var lines = LineIndex(text: "")
    /// The selection and scroll position of its last view (a tab switch).
    @ObservationIgnored var viewState = DocumentViewState()

    @ObservationIgnored private let files: LocalFileWorkspace
    @ObservationIgnored private var baseline: (version: FileVersion, digest: ContentDigest)?
    @ObservationIgnored private var savedText = ""
    @ObservationIgnored private var highlighter: SyntaxHighlighter?
    @ObservationIgnored private var parsedGeneration = -1
    /// The text generation a parse is running for; -1 when none runs.
    @ObservationIgnored private var parsingGeneration = -1
    @ObservationIgnored private var parseTask: Task<Void, Never>?
    /// The highlighter dropping its tree; a parse waits for it.
    @ObservationIgnored private var forgetting: Task<Void, Never>?
    @ObservationIgnored private var editTask: Task<Void, Never>?
    @ObservationIgnored private let observer = StorageObserver()
    @ObservationIgnored private var isReplacingText = false
    /// Edits the user made: a read that ends after one keeps the text.
    @ObservationIgnored private var edits = 0
    /// Its view went away and no other shows it: it is not parsed until
    /// one does (`viewAppeared`), so it holds no syntax tree (RISKS Q36).
    @ObservationIgnored private var isHidden = false
    /// The save running now; the next one waits for it.
    @ObservationIgnored private var writing: Task<SaveOutcome, Never>?

    init(key: DocumentKey, openedPath: String, files: LocalFileWorkspace) {
        self.key = key
        self.openedPath = openedPath
        self.files = files
        root = files.root
        fileName = (openedPath as NSString).lastPathComponent
        language = SyntaxLanguage.detect(fileName: fileName)
        observer.onEdit = { [weak self] in self?.textEdited() }
        storage.delegate = observer
    }

    /// The path under the workspace's folder ("src/Billing.php").
    var relativePath: String {
        LocalFileWorkspace.relativePath(openedPath, in: root) ?? openedPath
    }

    /// Whether the user may switch editing on, and why not.
    var editingRefusal: String? {
        switch content {
        case .loading: return "The file is still being read."
        case .binary: return "A binary file is not edited."
        case .failed: return "The file could not be read."
        case .text: break
        }
        if isTruncated { return "Only the start of this large file is shown; it is not edited here." }
        if format?.isEditable == false { return "The file is not UTF-8 or UTF-16 text; it is not edited here." }
        if diskState == .deleted && !isDirty { return "The file was deleted on disk." }
        return nil
    }

    // MARK: Reading (06.7)

    /// Reads the file off the main thread and shows it: whole up to
    /// `FileOpenPolicy.fullTextLimit`, the start of a larger one.
    func load() async {
        let files = files
        let path = key.canonicalPath
        let editsBefore = edits
        let result = await Task.detached(priority: .userInitiated) { () -> Result<Loaded, FileProblem> in
            do throws(FileProblem) {
                return .success(try Loaded.read(path, in: files))
            } catch {
                return .failure(error)
            }
        }.value
        // The user typed while the file was read: the text stays, and the
        // file read is only compared with the version the text is based on.
        guard edits == editsBefore else {
            switch result {
            case .success(let loaded):
                if !syncIfUnchanged(loaded.snapshot.version, loaded.snapshot.digest) { diskState = .changed }
            case .failure(.missing):
                diskState = .deleted
            case .failure:
                break
            }
            return
        }
        switch result {
        case .failure(let problem):
            readFailed(problem)
        case .success(let loaded):
            fileSize = loaded.snapshot.version.size
            isTruncated = loaded.snapshot.isTruncated
            baseline = (loaded.snapshot.version, loaded.snapshot.digest)
            diskState = .inSync
            problem = nil
            guard let text = loaded.text, let format = loaded.format else {
                content = .binary
                format = nil
                replaceText(with: "", lines: LineIndex(text: ""))
                return
            }
            self.format = format
            replaceText(with: text, lines: loaded.lines)
            savedText = text
            isDirty = false
            undoManager.removeAllActions()
            content = .text
            startHighlighting()
        }
    }

    /// A read that failed never takes the shown text away: a file deleted
    /// on disk is marked so, and unsaved changes stay with a note. Else the
    /// problem is shown instead of the text, until a change of the file
    /// reads it again (`checkDisk`).
    private func readFailed(_ problem: FileProblem) {
        if case .missing = problem, content == .text || content == .binary {
            diskState = .deleted
        } else if content == .text && isDirty {
            self.problem = "Not read again: \(problem.description) Your text is kept."
        } else {
            content = .failed(problem.description)
            highlight = .plain(nil)
        }
    }

    /// What a read gives: the snapshot and its text, decoded off the main thread.
    private struct Loaded: Sendable {
        let snapshot: FileSnapshot
        let text: String?
        let format: TextFileFormat?
        /// Counted here, off the main thread: a 10 MB file has many lines.
        let lines: LineIndex

        init(snapshot: FileSnapshot, text: String?, format: TextFileFormat?) {
            self.snapshot = snapshot
            self.text = text
            self.format = format
            lines = LineIndex(text: text ?? "")
        }

        static func read(_ path: String, in files: LocalFileWorkspace) throws(FileProblem) -> Loaded {
            let size = try files.version(of: path)?.size ?? 0
            let limit =
                size > Int64(FileOpenPolicy.fullTextLimit) ? FileOpenPolicy.previewLimit : FileOpenPolicy.fullTextLimit
            let snapshot = try files.read(path, limit: limit)
            let decoded = TextFileCoding.decode(snapshot.data)
            if snapshot.isTruncated, case .text(_, let format) = decoded, format.encoding == .unknown8Bit {
                // The cut may fall inside a UTF-8 character: drop its first bytes.
                for count in 1...3 {
                    if case .text(let text, let format) = TextFileCoding.decode(snapshot.data.dropLast(count)),
                        format.encoding != .unknown8Bit
                    {
                        return Loaded(snapshot: snapshot, text: text, format: format)
                    }
                }
            }
            switch decoded {
            case .text(let text, let format): return Loaded(snapshot: snapshot, text: text, format: format)
            case .binary: return Loaded(snapshot: snapshot, text: nil, format: nil)
            }
        }
    }

    private func replaceText(with text: String, lines: LineIndex) {
        isReplacingText = true
        storage.setAttributedString(
            NSAttributedString(
                string: text,
                attributes: [.font: DesignTokens.editorFont, .foregroundColor: DesignTokens.editorForeground.nsColor]))
        isReplacingText = false
        textGeneration += 1
        self.lines = lines
    }

    // MARK: Editing

    /// Switches editing on (06.3); nothing happens when it is refused.
    func startEditing() {
        guard editingRefusal == nil else { return }
        isEditing = true
    }

    /// Back to read-only; refused while there are unsaved changes.
    func stopEditing() {
        guard !isDirty else { return }
        isEditing = false
    }

    private func textEdited() {
        guard !isReplacingText else { return }
        textGeneration += 1
        edits += 1
        isDirty = true
        problem = nil
        editTask?.cancel()
        // After a short pause: the line numbers, the dirty mark (an undo back
        // to the saved text is clean again) and the highlighting.
        editTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard let self, !Task.isCancelled else { return }
            let text = storage.string
            let generation = textGeneration
            isDirty = text != savedText
            reparse(text)
            let lines = await Task.detached(priority: .userInitiated) { LineIndex(text: text) }.value
            if generation == textGeneration { self.lines = lines }
        }
    }

    // MARK: Saving (06.5, 06.10)

    enum SaveOutcome: Equatable {
        case saved
        /// The file changed or disappeared on disk: nothing was written.
        case conflict
        case failed(String)
        case notSaved
    }

    /// Writes the buffer over the version that was read. A changed or
    /// deleted file is a conflict: the file keeps what is on disk and the
    /// user chooses (`overwrite`, `saveRecreating`, `load`).
    @discardableResult
    func save() async -> SaveOutcome {
        await oneWriteAtATime { [self] in
            guard isDirty || diskState != .inSync else { return .notSaved }
            guard let baseline, diskState != .deleted else {
                if diskState == .deleted { return .conflict }
                return .notSaved
            }
            return await write(expected: baseline.version, digest: baseline.digest)
        }
    }

    /// Saves over a file another program changed, after the user chose to.
    @discardableResult
    func overwrite() async -> SaveOutcome {
        await oneWriteAtATime { [self] in
            let files = files
            let path = key.canonicalPath
            let current = await Task.detached { try? files.version(of: path) }.value
            return await write(expected: current, digest: nil)
        }
    }

    /// Writes a file that was deleted on disk, after the user chose to.
    @discardableResult
    func saveRecreating() async -> SaveOutcome {
        await oneWriteAtATime { [self] in await write(expected: nil, digest: nil) }
    }

    /// Runs a save once the one before it has finished. Two at once (Cmd+S
    /// twice) would compare the second write with the version the first
    /// one replaced and report the user's own save as another program's.
    private func oneWriteAtATime(
        _ save: @escaping @Sendable @MainActor () async -> SaveOutcome
    ) async -> SaveOutcome {
        let previous = writing
        let next = Task { @MainActor in
            _ = await previous?.value
            return await save()
        }
        writing = next
        return await next.value
    }

    private func write(expected: FileVersion?, digest: ContentDigest?) async -> SaveOutcome {
        guard content == .text, let format, editingRefusal == nil || diskState == .deleted else { return .notSaved }
        let text = storage.string
        let data: Data
        do throws(FileProblem) {
            data = try TextFileCoding.encode(text, as: format)
        } catch {
            problem = error.description
            return .failed(error.description)
        }
        let files = files
        let path = key.canonicalPath
        let result = await Task.detached(priority: .userInitiated) { () -> Result<FileVersion, FileProblem> in
            do throws(FileProblem) {
                return .success(try files.write(data, to: path, expected: expected, digest: digest))
            } catch {
                return .failure(error)
            }
        }.value
        switch result {
        case .success(let version):
            baseline = (version, ContentDigest(data))
            savedText = text
            isDirty = storage.string != text
            diskState = .inSync
            problem = nil
            savedAt = Date()
            return .saved
        case .failure(.changedOnDisk):
            diskState = .changed
            return .conflict
        case .failure(.missing):
            diskState = .deleted
            return .conflict
        case .failure(let problem):
            self.problem = "Not saved: \(problem.description) The file on disk was not changed."
            return .failed(problem.description)
        }
    }

    // MARK: The file on disk (06.8)

    /// Compares the file on disk with the buffer's version, after the
    /// watcher reported a change: an unchanged buffer follows the file; a
    /// changed one keeps the user's text and says the file changed.
    func checkDisk() async {
        // Not read before: the file may be back, or readable now.
        if case .failed = content {
            await load()
            return
        }
        guard let baseline, content == .text || content == .binary else { return }
        let files = files
        let path = key.canonicalPath
        let current = await Task.detached { () -> (FileVersion, ContentDigest?)? in
            guard let version = try? files.version(of: path) else { return nil }
            if version == baseline.version { return (version, baseline.digest) }
            let digest = (try? files.read(path, limit: Int(min(version.size, Int64(FileOpenPolicy.fullTextLimit)))))?
                .digest
            return (version, digest)
        }.value
        guard let (version, digest) = current else {
            diskState = .deleted
            return
        }
        if syncIfUnchanged(version, digest) { return }
        if isDirty {
            diskState = .changed
        } else {
            await load()
        }
    }

    /// Whether the file on disk is the version the buffer is based on, or
    /// has its bytes under a new date or inode. Then the buffer is in sync
    /// with it again, unsaved changes or not: a deleted or changed file put
    /// back as it was (`git stash pop`) no longer stands in the way of a save.
    private func syncIfUnchanged(_ version: FileVersion, _ digest: ContentDigest?) -> Bool {
        guard let baseline, version == baseline.version || digest == baseline.digest else { return false }
        self.baseline = (version, baseline.digest)
        if diskState != .inSync { diskState = .inSync }
        return true
    }

    // MARK: Highlighting (06.11)

    private func startHighlighting() {
        guard let language else {
            highlight = .plain(nil)
            return
        }
        guard storage.length <= SyntaxHighlighter.sizeLimit else {
            highlight = .plain(Self.tooLargeReason(storage.length))
            return
        }
        if highlighter == nil {
            do throws(SyntaxProblem) {
                highlighter = try SyntaxHighlighter(language: language)
            } catch {
                highlight = .plain(error.description)
                return
            }
        }
        reparse(storage.string)
    }

    static func tooLargeReason(_ length: Int) -> String {
        let size = ByteCountFormatter.string(fromByteCount: Int64(length), countStyle: .file)
        let limit = ByteCountFormatter.string(fromByteCount: Int64(SyntaxHighlighter.sizeLimit), countStyle: .file)
        return "Not highlighted: \(size) of text is above the \(limit) limit."
    }

    private func reparse(_ text: String) {
        guard let highlighter, language != nil else { return }
        guard (text as NSString).length <= SyntaxHighlighter.sizeLimit else {
            highlight = .plain(Self.tooLargeReason((text as NSString).length))
            return
        }
        // Parsed once a view shows it again: an edit's pause that ends
        // after the view went away, or a reload, builds no tree.
        guard !isHidden else {
            if highlight != .parsing { highlight = .parsing }
            return
        }
        parseTask?.cancel()
        let generation = textGeneration
        if highlight != .ready { highlight = .parsing }
        let forgetting = forgetting
        parsingGeneration = generation
        parseTask = Task { [weak self] in
            await forgetting?.value
            let parsed = await highlighter.setText(text)
            guard let self, !Task.isCancelled else { return }
            parsingGeneration = -1
            parsedGeneration = parsed ? generation : -1
            highlight = parsed ? .ready : .plain(Self.tooLargeReason((text as NSString).length))
            highlightRevision += 1
        }
    }

    /// The document's view went away (a tab or project switch, the editor
    /// hidden): the highlighter drops its tree, which costs memory; the next
    /// view parses again (`viewAppeared`).
    func viewDisappeared() {
        isHidden = true
        guard let highlighter, highlight == .ready || highlight == .parsing else { return }
        parseTask?.cancel()
        parsedGeneration = -1
        parsingGeneration = -1
        highlight = .parsing
        forgetting = Task { await highlighter.forget() }
    }

    /// A view shows the document: it is parsed if it is not.
    func viewAppeared() {
        isHidden = false
        guard content == .text, language != nil, highlight != .ready else { return }
        if highlighter == nil {
            startHighlighting()
        } else if parsingGeneration != textGeneration {
            // Not already being parsed (as right after `load`).
            reparse(storage.string)
        }
    }

    /// The spans of a range of the current text, or nil when the text
    /// changed since the last parse (the next revision brings them).
    func spans(in range: NSRange) async -> [SyntaxSpan]? {
        guard let highlighter, highlight == .ready, parsedGeneration == textGeneration else { return nil }
        let generation = textGeneration
        let spans = await highlighter.spans(in: range)
        return generation == textGeneration ? spans : nil
    }

    /// Parses done by this document's highlighter (tests: a theme switch adds none).
    func parseCount() async -> Int {
        await highlighter?.parses ?? 0
    }

    /// Whether the highlighter holds a parsed tree (tests: a hidden document does not).
    func highlighterHasTree() async -> Bool {
        await highlighter?.hasTree ?? false
    }

    /// Whether the highlighter ever ran on the main thread (tests of 06.11).
    func highlighterRanOnMainThread() async -> Bool {
        await highlighter?.ranOnMainThread ?? false
    }
}

/// Reports edits of the text storage; programmatic replacements are
/// filtered out by the document. The storage is edited on the main thread
/// only (by its text view or the document).
@MainActor
private final class StorageObserver: NSObject, @preconcurrency NSTextStorageDelegate {
    var onEdit: (() -> Void)?

    func textStorage(
        _ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        guard editedMask.contains(.editedCharacters) else { return }
        onEdit?()
    }
}

/// Where each line starts, for the line numbers (UTF-16 offsets).
struct LineIndex: Equatable {
    private(set) var starts: [Int] = [0]

    init(text: String) {
        var offset = 0
        var previousWasCR = false
        for unit in text.utf16 {
            offset += 1
            if unit == 0x0A {
                // "\r\n" is one line break: its start was taken at "\r".
                if previousWasCR { starts[starts.count - 1] = offset } else { starts.append(offset) }
            } else if unit == 0x0D {
                starts.append(offset)
            }
            previousWasCR = unit == 0x0D
        }
    }

    var count: Int { starts.count }

    /// The 0-based line of a UTF-16 offset.
    func line(at offset: Int) -> Int {
        var low = 0
        var high = starts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if starts[middle] <= offset { low = middle } else { high = middle - 1 }
        }
        return low
    }
}
