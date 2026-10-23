# ADR-013 — Editor: save as you type and draft recovery

Date: 2026-10-22
Status: accepted (the user's decision, 2026-10-22, at the start of phase 10)
Phase: 10

## Context and requirement

Phase 06 made the editor read-only first: a file opened read-only, Edit switched typing on, Save (⌘S) wrote it, Done went back to read-only; closing a dirty file, Revert and Quit asked; nothing survived a crash ("recovery of unsaved text — phase 10", RISKS Q10). The user edits rarely and next to agents that write the same files.

On 2026-10-22 the user decided two things for phase 10:

1. **Save as you type, as in PhpStorm.** A change of the phase's scope (step 10.11). The user does not want to think about saving: a file opens editable and is written as they type.
2. **Editor drafts are restored (10.7).** Together with saving as you type they cover what could not be written: a conflict with an agent's change, a write error, the last seconds before a crash.

Constraints the user set: an agent's change on disk is never overwritten silently; the app's own writes must not reload its buffer or cause a storm of tree or Git updates; a draft never goes into the project's file; drafts are readable by the user only; a write error is shown without a retry loop.

## Options

1. **Autosave through the phase 06 save, drafts in AIDesk's data** (chosen). Every write is the existing atomic save with its version check, so a conflict stays a conflict; the draft is a separate small file under the data directory, written atomically on a slower timer only while the buffer differs from the disk.
2. Autosave only, no drafts. Loses the text of a conflict or a failed write at a crash, and the last pause before it.
3. Drafts only (the read-only mode kept, Save explicit). Not what the user asked.
4. Write the buffer into a sibling file of the project (`.file.swp`). Rejected: it puts AIDesk files into the user's repository, where agents and Git see them.

## Decision

### Saving as you type

- A file opens **editable at once**; the read-only mode, Edit and Done are removed. Read-only stay only the limited files of phase 06: binary (not shown), above 10 MB (the first 1 MB shown), not UTF-8 or UTF-16 (ISO Latin 1), and a file that cannot be read.
- **Autosave triggers:** a pause in typing (1.5 s by default; Settings → Editor, 1–2 s), the text losing the focus (the terminal, another file or diff tab, another session, another app), switching or closing a file, closing the window, Quit. ⌘S saves at once. Settings → Editor → "Save files as you type" is on by default; off, the phase 06 behaviour of Save / close asking returns (without the read-only mode).
- **Every autosave is the phase 06 save:** atomic (temporary file and rename), written only over the version that was read (size, time, inode, the bytes when only the time changed), keeping the encoding, the line endings and the permissions, no formatting of any kind. A buffer equal to the disk writes nothing. Saves of one document run one after the other.
- **A file changed on disk** (an agent wrote it) is a conflict: nothing is written, the banner "The file changed on disk" offers Reload from Disk or Overwrite, and the autosave of that file pauses until the user chooses. A deleted file is the same with Save to Recreate.
- **A failed write** (no permission, a full disk, a folder gone) shows a banner with the reason and does not retry by itself; the next edit, ⌘S or a focus loss tries once more. The text stays in the buffer and in its draft.
- **Undo** works across autosaves while the file is open (the text view's own undo; an autosave does not clear it). **Revert to Opened Version…** (in the ⋯ menu, with a confirmation) puts back the text the file had when it was opened and saves it as usual. With save as you type off, **Discard Unsaved Changes…** (⋯ menu, with a confirmation) reads the file again and writes nothing.
- **Closing** a file, the window and Quit ask nothing when everything is written; they write what waits first. They ask only about buffers that could not be written (a conflict or a failed write), naming them; their drafts stay, so a crash or a Discard is not the only copy.
- **The status line** says "Saving…", "Saved 12:04:05" or "Not saved — <reason>".
- **The app's own writes** are known to the document (the version it wrote is its new baseline), so the watcher's report of that write reads nothing back into the buffer; a report of a path the app wrote in the last 3 s lists no folder while the file is still the version the app wrote (another program's delete, rename or write of it in those seconds is a change like any other); the tree lists a folder only when names changed (a rename onto the same name changes none), and Git's status follows its normal debounce (once per 2 s at most, only when the Changes tab or a diff is shown).
- **Accepted risk:** an agent may read the file between two autosaves, in the middle of the user's typing (RISKS Q44).

### Drafts

- **Where:** `<data root>/drafts/<SHA-256 of workspace ID + canonical path>.json`, the folder 0700, the files 0600, written atomically (temporary file, fsync, rename, fsync of the folder); a temporary file a crash left is removed at the next launch only, never while documents may be writing. A draft holds the workspace ID, the canonical path, the text, the file's format, the baseline it was based on (size, modification time to the nanosecond, inode, digest), the text at opening (for Revert) and the time. It is not in SQLite (no migration), and it is never written into the project.
- **When:** at most every 5 s while a document's buffer differs from what is on disk, and at once when a save fails or a conflict appears; a buffer that matches the disk again (saved, reverted, reloaded) deletes its draft. A draft is deleted after a save that writes its text, Discard, Reload from Disk and Close with Don't Save; Quit deletes the drafts of the files it gives up only after its last question (a Cancel keeps them). A draft that cannot be written is said in the editor's banner, once per attempt, not retried in a loop.
- **After a crash or a restart:** the launch lists the drafts and does not open files by itself. When a file with a draft is opened (from the tree, Find File, or the "Unsaved drafts" banner that lists them), it opens with the draft's text and the banner "Restore Changes / Discard": Restore keeps the draft's text in the buffer (then autosaved as usual), Discard deletes the draft and shows the file. When the file changed on disk since the draft's baseline, the restored text is a conflict: Reload from Disk or Overwrite, as any other; the text stays based on the draft's baseline, so neither a save nor the next launch's draft takes the other version for its base, and neither the draft nor the file is lost until the user chooses. A draft whose file is gone (or is no longer text the editor edits: binary, above the size limit, another encoding) still opens with its text: a deleted file offers Save to Recreate in the draft's encoding and line endings, another one is a conflict (Overwrite), and Discard shows the file as it is.
- **Cost:** a draft is written only while something is unwritten (normally none: autosave writes the file within 1.5 s); its cost and the autosave's are measured in perf-smoke (CPU, disk writes a minute) and in the typing measurement.

## Evidence

Phase 10 report `validation/10-recovery.md` (10.7, 10.11, the typing measurement) and the tests named there.

## Affected contracts

`UX.md` ("Files"), `PRODUCT.md` (R08 and the proposed behaviour), `DATA-MODEL.md` (OpenDocument, drafts), `ARCHITECTURE.md` (data files: `drafts/`), `DESIGN-SYSTEM.md` / `design/` (the editor's boards), RISKS Q10 and Q44, phase 06 UI tests (`FilesUITests`), `ACCEPTANCE.md` A13.

## Revision conditions

The user wants a read-only mode back for some files, a different delay, or drafts kept longer; an agent's edits are lost or a conflict is missed; the measured cost of typing is beyond the perf-smoke threshold.
