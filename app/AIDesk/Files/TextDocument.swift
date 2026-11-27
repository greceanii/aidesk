import AIDeskCore
import AIDeskSyntax
import AppKit
import Observation

/// One open file (06.3–06.7, 06.10, 06.11; saved as you type and kept as a
/// draft since phase 10, ADR-013).
///
/// The buffer (`storage`) belongs to the document, not to a view: it stays
/// with its key — the workspace and the canonical path — while the window
/// shows another session or project, until it is saved, reverted or closed
/// (06.6). A text file opens editable (phase 10); the limited files of 06.7
/// stay read-only. Saving writes the bytes in the file's own encoding and
/// line endings, atomically, and only over the version that was read (06.4,
/// 06.5): after a pause in typing, when the focus leaves, on ⌘S, a file
/// switch, a close and Quit. A file changed on disk is never written over;
/// its autosave waits for the user's choice. What is not written yet is
/// kept as a draft in AIDesk's data (`DraftStore`) and offered again after
/// a crash.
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

    /// A draft of an earlier launch shown in the buffer, until the user
    /// restores or discards it (10.7).
    struct RecoveredDraft: Equatable {
        let savedAt: Date
        /// The file changed on disk since the draft's text was based on it:
        /// restoring it is a conflict.
        let fileChanged: Bool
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
    private(set) var isDirty = false
    /// A write runs now ("Saving…" in the status line).
    private(set) var isSaving = false
    /// A draft of an earlier launch waiting for Restore Changes / Discard.
    private(set) var recoveredDraft: RecoveredDraft?
    /// The text the file had when it was opened ("Revert to Opened Version").
    private(set) var openedText: String?
    private(set) var diskState: DiskState = .inSync
    /// The last save problem, shown above the text until the next save.
    var problem: String?
    /// The reason of the last failed write, short, for the status line.
    private(set) var writeError: String?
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
    /// The find bar of this file (phase 21, F33).
    let find = EditorFind()
    /// A picture's or an SVG's zoom and facts (phase 22, F38).
    let image = ImageViewState()
    /// Text, Markdown, SVG or a picture, by the file's extension (F38).
    let viewKind: FileViewKind
    /// Open as Text was chosen for a picture that could not be shown.
    var showsImageAsText = false
    /// A place the text view selects and scrolls to: a match of the find
    /// bar or a line Find in Files opened (F33).
    private(set) var reveal: TextReveal?
    /// The last reveal a text view showed: a view made again later (a tab
    /// switch) keeps its own scroll position.
    @ObservationIgnored var shownRevealSerial = 0
    /// A line asked for before the text was read.
    @ObservationIgnored private var pendingLine: (line: Int, column: Int, length: Int)?

    @ObservationIgnored private let files: LocalFileWorkspace
    @ObservationIgnored private var baseline: (version: FileVersion, digest: ContentDigest)?
    /// The file a recovered draft is shown over, as it was read: Discard
    /// goes back to it. Nil when the file could not be shown (gone, binary).
    @ObservationIgnored private var recoveredOver: (version: FileVersion, digest: ContentDigest)?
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
    /// Save as you type and its delay (Settings → Editor); nil never autosaves.
    @ObservationIgnored var settings: EditorSettings?
    /// Where the unwritten text is kept (10.7); nil keeps no draft.
    @ObservationIgnored var drafts: DraftStore?
    /// After each write of the file: the model tells its own writes from
    /// another program's, so they list no folder again (10.11).
    @ObservationIgnored var onWrite: ((String, FileVersion) -> Void)?
    /// A draft of an earlier launch, shown once the file is read.
    @ObservationIgnored var pendingDraft: EditorDraft?
    @ObservationIgnored private var autosaveTask: Task<Void, Never>?
    @ObservationIgnored private var draftTask: Task<Void, Never>?
    /// The draft writes and removals, one after the other.
    @ObservationIgnored private var draftQueue: Task<Void, Never>?
    @ObservationIgnored private var hasDraft = false
    /// A write failed since the last edit: no autosave until the next one,
    /// so a full disk is not retried in a loop.
    @ObservationIgnored private var writeFailedSinceEdit = false

    /// How often the unwritten text is kept as a draft while typing (tests shorten it).
    @ObservationIgnored var draftInterval = Duration.seconds(5)
    /// Writes of the file that succeeded and failed since it was opened
    /// (the tests and the typing measurement).
    @ObservationIgnored private(set) var writes = 0
    @ObservationIgnored private(set) var failedWrites = 0
    /// Drafts written, and drafts that could not be written, since it was
    /// opened (the tests and the typing measurement).
    @ObservationIgnored private(set) var draftWrites = 0
    @ObservationIgnored private(set) var failedDraftWrites = 0

    init(key: DocumentKey, openedPath: String, files: LocalFileWorkspace) {
        self.key = key
        self.openedPath = openedPath
        self.files = files
        realPath = key.canonicalPath
        root = files.root
        fileName = (openedPath as NSString).lastPathComponent
        language = SyntaxLanguage.detect(fileName: fileName)
        viewKind = FileViewKind.of(openedPath)
        observer.onEdit = { [weak self] in self?.textEdited() }
        storage.delegate = observer
    }

    /// A picture file is shown as a picture, unless Open as Text was chosen
    /// (F38). Its content is usually `.binary`; a picture that decodes as
    /// text is still shown as a picture.
    var showsPicture: Bool { viewKind == .picture && !showsImageAsText }

    /// The path under the workspace's folder ("src/Billing.php").
    var relativePath: String {
        LocalFileWorkspace.relativePath(openedPath, in: root) ?? openedPath
    }

    /// Why the buffer is not on disk, in words (the close and Quit questions).
    var unwrittenReason: String {
        if recoveredDraft != nil { return "recovered changes wait for Restore Changes or Discard" }
        if isGuardedLink { return "the file is now reached through a link outside the project" }
        switch diskState {
        case .changed: return "the file changed on disk"
        case .deleted: return "the file was deleted on disk"
        case .inSync: return problem.map { "the write failed (\($0))" } ?? "the changes are not saved yet"
        }
    }

    /// Typing goes into the file: a text file that is read whole.
    var isEditable: Bool { content == .text && readOnlyReason == nil }

    /// Why the file is read-only, or nil (the limited files of 06.7).
    var readOnlyReason: String? {
        switch content {
        case .loading: return "The file is still being read."
        case .binary: return "A binary file is not edited."
        case .failed: return "The file could not be read."
        case .text: break
        }
        if isTruncated { return "Only the start of this large file is shown; it is not edited here." }
        if format?.isEditable == false { return "The file is not UTF-8 or UTF-16 text; it is not edited here." }
        if diskState == .deleted && !isDirty { return "The file was deleted on disk." }
        if isGuardedLink { return "This link leads outside the project; Edit Anyway turns editing on." }
        return nil
    }

    /// Where the file really is, as of the last read, disk check or save: a
    /// folder above it can become a link after it was opened (SEC-05).
    private(set) var realPath: String

    /// The file is reached through a link to somewhere outside the workspace's
    /// folder (SEC-05). The tab shows the link's name, and typing is saved at
    /// once, so a file such as a shell's startup file is not edited without
    /// the user saying so.
    var leadsOutsideTheProject: Bool {
        LocalFileWorkspace.relativePath(realPath, in: root) == nil
    }

    /// Where the user chose Edit Anyway: only there, while the document is open.
    private var allowedOutsidePath: String?

    /// Nothing is written while this is so.
    var isGuardedLink: Bool { leadsOutsideTheProject && allowedOutsidePath != realPath }

    /// Edit Anyway means something: the text could be typed in. A binary,
    /// partly read or still unread file has its own read-only reason.
    var offersEditAnyway: Bool {
        isGuardedLink && content == .text && format?.isEditable == true && !isTruncated
    }

    /// Edit Anyway: typing and saving go to the file it names.
    func allowEditingOutsideTheProject() {
        allowedOutsidePath = realPath
    }

    /// Looks again at where the file really is.
    private func refreshRealPath() async {
        let path = key.canonicalPath
        let real = await Task.detached { LocalFileWorkspace.realLocation(of: path) }.value
        if real != realPath { realPath = real }
    }

    // MARK: Reading (06.7)

    /// Reads the file off the main thread and shows it: whole up to
    /// `FileOpenPolicy.fullTextLimit`, the start of a larger one.
    func load() async {
        let editsBefore = edits
        await refreshRealPath()
        let files = files
        let path = key.canonicalPath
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
            if let draft = pendingDraft {
                pendingDraft = nil
                var missing = false
                if case .missing = problem { missing = true }
                adoptWithoutFile(draft, missing: missing)
            } else {
                readFailed(problem)
            }
        case .success(let loaded):
            if let draft = pendingDraft, !loaded.isEditableText {
                pendingDraft = nil
                adoptWithoutFile(draft, missing: false)
                return
            }
            fileSize = loaded.snapshot.version.size
            isTruncated = loaded.snapshot.isTruncated
            baseline = (loaded.snapshot.version, loaded.snapshot.digest)
            diskState = .inSync
            problem = nil
            guard let text = loaded.text, let format = loaded.format else {
                content = .binary
                format = nil
                replaceText(with: "", lines: LineIndex(text: ""))
                isDirty = false
                recoveredDraft = nil
                removeDraft()
                return
            }
            self.format = format
            replaceText(with: text, lines: loaded.lines)
            savedText = text
            if openedText == nil { openedText = text }
            isDirty = false
            recoveredDraft = nil
            undoManager.removeAllActions()
            content = .text
            revealPendingLine()
            if let draft = pendingDraft {
                pendingDraft = nil
                adopt(draft, over: loaded.snapshot)
            }
            if !isDirty { removeDraft() }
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

        /// Text the editor edits: whole, in UTF-8 or UTF-16.
        var isEditableText: Bool { text != nil && format?.isEditable == true && !snapshot.isTruncated }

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

    private func textEdited() {
        guard !isReplacingText else { return }
        textGeneration += 1
        edits += 1
        isDirty = true
        problem = nil
        writeFailedSinceEdit = false
        // Typing into a recovered draft keeps it.
        if recoveredDraft != nil { restoreDraft() }
        scheduleAutosave()
        scheduleDraft()
        editTask?.cancel()
        // After a short pause: the line numbers, the dirty mark (an undo back
        // to the saved text is clean again) and the highlighting.
        editTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard let self, !Task.isCancelled else { return }
            let text = storage.string
            let generation = textGeneration
            isDirty = text != savedText
            if !isDirty { removeDraft() }
            reparse(text)
            let lines = await Task.detached(priority: .userInitiated) { LineIndex(text: text) }.value
            if generation == textGeneration { self.lines = lines }
        }
    }

    /// Puts back the text the file had when it was opened, after the user
    /// confirmed; it is saved as any edit.
    func revertToOpened() async {
        guard let openedText, content == .text, storage.string != openedText else { return }
        replaceText(with: openedText, lines: LineIndex(text: openedText))
        undoManager.removeAllActions()
        isDirty = openedText != savedText
        writeFailedSinceEdit = false
        recoveredDraft = nil
        reparse(openedText)
        if isDirty { await save() } else { removeDraft() }
    }

    // MARK: Saving as you type (10.11)

    /// Whether an autosave may write now: the user wants it, the file is
    /// editable and in sync, and no write failed since the last edit.
    private var mayAutosave: Bool {
        settings?.autosave == true && isEditable && isDirty && diskState == .inSync && recoveredDraft == nil
            && !writeFailedSinceEdit
    }

    private func scheduleAutosave() {
        autosaveTask?.cancel()
        guard let delay = settings?.autosaveDelay else { return }
        autosaveTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled else { return }
            if mayAutosave { await save() }
        }
    }

    /// Writes what waits at once, if an autosave may (the focus left, a
    /// file switch, a close, the window closing, Quit). True when nothing
    /// is left unwritten.
    @discardableResult
    func flush() async -> Bool {
        autosaveTask?.cancel()
        autosaveTask = nil
        if mayAutosave { await save() }
        return !isDirty && diskState == .inSync
    }

    /// Before what the user confirmed and needs the file on disk (Rename…,
    /// Delete…): as `flush`, also with autosave off. A conflict or a draft to
    /// decide on is still the user's. True when no edit is left unwritten.
    func saveBeforeFileAction() async -> Bool {
        autosaveTask?.cancel()
        autosaveTask = nil
        if isEditable, isDirty, diskState == .inSync, recoveredDraft == nil { await save() }
        return !isDirty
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
        // What the guard says is about the moment of the write, not of the
        // last look: no report of the watcher has to come first.
        await refreshRealPath()
        guard content == .text, let format, !isGuardedLink, readOnlyReason == nil || diskState == .deleted else {
            return .notSaved
        }
        let text = storage.string
        // The buffer is what the file holds: nothing to write.
        if text == savedText && diskState == .inSync && expected == baseline?.version {
            isDirty = false
            removeDraft()
            return .notSaved
        }
        isSaving = true
        defer { isSaving = false }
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
            // A recovered draft written (Overwrite, Save to Recreate) is resolved.
            recoveredDraft = nil
            problem = nil
            writeError = nil
            writes += 1
            savedAt = Date()
            onWrite?(path, version)
            if !isDirty { removeDraft() }
            return .saved
        case .failure(.changedOnDisk):
            diskState = .changed
            writeDraftNow()
            return .conflict
        case .failure(.missing):
            diskState = .deleted
            writeDraftNow()
            return .conflict
        case .failure(let problem):
            self.problem = "\(problem.description) The file on disk was not changed; your text is kept."
            writeError = problem.description
            failedWrites += 1
            writeFailedSinceEdit = true
            writeDraftNow()
            return .failed(problem.description)
        }
    }

    // MARK: The file on disk (06.8)

    /// Compares the file on disk with the buffer's version, after the
    /// watcher reported a change: an unchanged buffer follows the file; a
    /// changed one keeps the user's text and says the file changed.
    func checkDisk() async {
        // A save of this document may be under way: its rename is what was
        // reported, and its new version is known once it ends.
        if let writing { _ = await writing.value }
        await refreshRealPath()
        // Not read before: the file may be back, or readable now.
        if case .failed = content {
            await load()
            return
        }
        guard let baseline, content == .text || content == .binary else { return }
        // A recovered draft over a changed file is a conflict already;
        // Discard compares the file again.
        if recoveredDraft?.fileChanged == true { return }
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
            if isDirty { writeDraftNow() }
            return
        }
        if syncIfUnchanged(version, digest) { return }
        if isDirty {
            diskState = .changed
            writeDraftNow()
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

    // MARK: Drafts (10.7)

    /// Shows a draft of an earlier launch over the file just read: the
    /// user restores or discards it. A file that changed since the draft
    /// was based on it makes the restore a conflict.
    private func adopt(_ draft: EditorDraft, over snapshot: FileSnapshot) {
        hasDraft = true
        guard draft.text != savedText else { return }
        replaceText(with: draft.text, lines: LineIndex(text: draft.text))
        isDirty = true
        let unchanged = draft.baseVersion == snapshot.version || draft.digest == snapshot.digest
        recoveredDraft = RecoveredDraft(savedAt: draft.savedAt, fileChanged: !unchanged)
        recoveredOver = baseline
        // The text stays based on the version it was written over, not on
        // the other program's: a save is then a conflict, and so is the
        // next launch's restore of this draft.
        if !unchanged, let digest = draft.digest { baseline = (draft.baseVersion, digest) }
    }

    /// A draft whose file is gone, or is no longer text the editor edits
    /// (binary, too large, another encoding): its text is the buffer, a
    /// conflict to resolve — Save to Recreate, Overwrite or Discard.
    private func adoptWithoutFile(_ draft: EditorDraft, missing: Bool) {
        hasDraft = true
        format = draft.textFormat ?? TextFileFormat(encoding: .utf8, lineEnding: .lf)
        isTruncated = false
        baseline = draft.digest.map { (draft.baseVersion, $0) }
        recoveredOver = nil
        savedText = ""
        replaceText(with: draft.text, lines: LineIndex(text: draft.text))
        undoManager.removeAllActions()
        isDirty = true
        diskState = missing ? .deleted : .inSync
        recoveredDraft = RecoveredDraft(savedAt: draft.savedAt, fileChanged: true)
        content = .text
        revealPendingLine()
        startHighlighting()
    }

    /// Restore Changes: the draft's text stays and is saved as usual, or is
    /// a conflict when the file changed meanwhile (Reload / Overwrite) or
    /// is gone (Save to Recreate).
    func restoreDraft() {
        guard let recovered = recoveredDraft else { return }
        recoveredDraft = nil
        if recovered.fileChanged {
            if diskState == .inSync { diskState = .changed }
        } else {
            Task { await flush() }
        }
    }

    /// Discard: the file as it is on disk; the draft goes.
    func discardDraft() {
        guard recoveredDraft != nil else { return }
        recoveredDraft = nil
        removeDraft()
        undoManager.removeAllActions()
        isDirty = false
        guard let recoveredOver else {
            // The file was not shown: it is read as it is now.
            content = .loading
            format = nil
            baseline = nil
            diskState = .inSync
            replaceText(with: "", lines: LineIndex(text: ""))
            Task { await load() }
            return
        }
        baseline = recoveredOver
        replaceText(with: savedText, lines: LineIndex(text: savedText))
        reparse(savedText)
        // It may have changed again while the draft was shown.
        Task { await checkDisk() }
    }

    /// The file is closed without its unwritten text, as the user chose.
    func discardForClose() {
        autosaveTask?.cancel()
        draftTask?.cancel()
        removeDraft()
    }

    /// Keeps the unwritten text at most every `draftInterval` while typing.
    private func scheduleDraft() {
        guard drafts != nil, draftTask == nil else { return }
        draftTask = Task { [weak self] in
            try? await Task.sleep(for: self?.draftInterval ?? .seconds(5))
            guard let self, !Task.isCancelled else { return }
            draftTask = nil
            if isDirty { writeDraft() }
        }
    }

    /// At once: a conflict or a failed write.
    private func writeDraftNow() {
        draftTask?.cancel()
        draftTask = nil
        writeDraft()
    }

    private func writeDraft() {
        guard let drafts, let baseline, content == .text, storage.string != savedText else { return }
        let draft = EditorDraft(
            workspace: key.workspace, canonicalPath: key.canonicalPath, openedPath: openedPath, text: storage.string,
            base: baseline.version, digest: baseline.digest, format: format, savedAt: Date())
        hasDraft = true
        enqueueDraftWork { [weak self] in
            do throws(FileProblem) {
                try drafts.write(draft)
                await self?.draftWriteEnded(nil)
            } catch {
                await self?.draftWriteEnded(error)
            }
        }
    }

    /// A draft that could not be written is said: the text would not come
    /// back after a crash. It is tried again with the next draft, not in a loop.
    private func draftWriteEnded(_ failure: FileProblem?) {
        guard let failure else {
            draftWrites += 1
            return
        }
        failedDraftWrites += 1
        guard isDirty, problem == nil else { return }
        problem =
            "The recovery copy of your unsaved text could not be written: \(failure.description) "
            + "Save the file to keep the text."
    }

    private func removeDraft() {
        guard let drafts, hasDraft else { return }
        hasDraft = false
        draftTask?.cancel()
        draftTask = nil
        let key = key
        enqueueDraftWork { drafts.remove(key) }
    }

    /// Draft writes and removals off the main thread, in their order.
    private func enqueueDraftWork(_ work: @escaping @Sendable () async -> Void) {
        let previous = draftQueue
        draftQueue = Task.detached(priority: .utility) {
            await previous?.value
            await work()
        }
    }

    /// Waits for the draft writes queued so far (tests, Quit).
    func draftsWritten() async {
        await draftQueue?.value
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

// MARK: Reveal (phase 21, F33)

/// A range for the text view to select and scroll to; `serial` tells a new
/// request from one already shown.
struct TextReveal: Equatable {
    let range: NSRange
    let serial: Int
    /// The text takes the keyboard focus (a result of Find in Files).
    var focuses = false
}

extension TextDocument {
    /// Selects `range` in the text view and scrolls to it.
    func reveal(_ range: NSRange, focuses: Bool = false) {
        reveal = TextReveal(range: range, serial: (reveal?.serial ?? shownRevealSerial) + 1, focuses: focuses)
    }

    /// Selects `length` characters at a 1-based line and its UTF-16
    /// column, once the text is read, and gives the text the focus.
    func revealLine(_ line: Int, column: Int = 0, length: Int = 0) {
        pendingLine = (line, column, length)
        if content == .text { revealPendingLine() }
    }

    fileprivate func revealPendingLine() {
        guard let pending = pendingLine else { return }
        pendingLine = nil
        let starts = lines.starts
        let index = min(max(0, pending.line - 1), starts.count - 1)
        let start = starts[index]
        let end = index + 1 < starts.count ? starts[index + 1] : storage.length
        let location = min(start + max(0, pending.column), end)
        reveal(NSRange(location: location, length: max(0, min(pending.length, end - location))), focuses: true)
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
