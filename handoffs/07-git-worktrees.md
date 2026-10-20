# Phase 07 handoff — Git, worktrees and diff viewing

Updated: 2026-10-20
Status: DONE
Phase file: [phases/07-git-worktrees.md](../phases/07-git-worktrees.md)
Phase start commit: 5fe194a (branch `phase-07`, created from `main` fast-forwarded to `origin/main` 5fe194a, the merge of PR #9 with phase 06)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1 (2026-10-20)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 07.1 | DONE | 9e0b7c3; `GitLocation`, `GitDotEntry`, `CommandLineGit.location`; core `GitLocationTests` | Main work tree, subfolder, linked worktree (`.git` file), no Git (no process), missing folder |
| 07.2 | DONE | 9e0b7c3; `GitTool`, `GitStatus.parse(porcelainV2:)`, `GitWorktree.parse(porcelainZ:)`; core `GitStatusParserTests`, `GitStatusTests`, `GitWorktreeListTests` | `-z` everywhere, absolute `git`, built environment, `--no-optional-locks`, literal pathspecs |
| 07.3 | DONE | 6824b39…fea4e67; `AppModel+Git`, `WorkspaceGit`, `FilesContext`; app `GitWorkspaceTests` | Workspace ↔ folder, branch, common dir; another repository / a gone folder shown, nothing rebound |
| 07.4 | DONE | `AppModel.attachWorktree` / `createWorktree`, `WorktreeSheet`; app and core tests; `GitUITests` (user) | New branch from a base, existing free branch, existing worktree, "Other Folder…" |
| 07.5 | DONE | `WorktreeChecks`, `WorktreeAttachRefusal`; core `WorktreeChecksTests`, `WorktreeCreationTests`; app `refusedRequestsCreateNothingAndForceNothing` | Never `--force` / `-B`; refusals change nothing in `.git` |
| 07.6 | DONE | `GitDiffParser`, `CommandLineGit.diff`, `DiffDocument`, `DiffTextView`, `ChangesPanel`; core `GitDiffTests`, app `GitWorkspaceTests`, `DiffRowsTests` | Groups kept apart; 4 MB per side, 16 MB of output, 30 000 lines |
| 07.7 | DONE | core `GitDiffParserTests`, `GitDiffTests` | Rename, delete, binary, empty, mode, quoted / tabbed / Unicode names, CRLF, no newline, unborn branch |
| 07.8 | DONE | app `aSharedFolderAndTwoWorktreesAreThreeEnvironments`, `dirtyBuffersStayWithTheirWorkspace`; snapshots `git-diff-*` | Header, tree, editor, diff, launch cwd |
| 07.9 | DONE | `WorkspaceGit` throttle; app `refreshesAreThrottled…`, `GitWatcherTests`; perf-git | Shown workspace only, status only while looked at, ≤ 1 per 2 s |
| 07.10 | DONE | 9e816ed (PRODUCT, RISKS, UX, phase file); core `GitReadOnlyTests`; `app/AGENTS.md` | No commit from the UI (user decision); reads never change `.git` |
| 07.11 | DONE | lint, core 256, app 203, Debug / Release, snapshots — `validation/07-git-worktrees.md` T01–T09; UI tests 30 of 30: the user's run, the rerun of the Git classes and the attach / refusals / deleted folder test (T13) | `RuntimeTests` burst test flaky also on 5fe194a (RISKS Q37) |
| 07.12 | DONE | perf-git T11; perf-smoke T10 (rows fea4e67 and 47c65c5, A/B with 5fe194a) | |
| 07.13 | DONE | "Running and manual checks" below | Steps 1, 2 by the user; step 3 by the agent at the user's request as a UI test (T14); step 4 (clean perf-smoke A/B) at the user's request (T10) |
| 07.14 | DONE | ARCHITECTURE, DATA-MODEL, UX, DESIGN-SYSTEM, RISKS, SOURCES, BUILD, app/AGENTS, report | STATUS, ACCEPTANCE (A12, A15, A16) |


## Environment

- Dirty files / changes by other authors: none (clean tree at 5fe194a).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB; the Mac was busy with other work during the afternoon's measurements (load 6–15).
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Git: `/opt/homebrew/bin/git` 2.52.0 (the app's first candidate), `/usr/bin/git` 2.50.1 (Apple Git-155).
- Engine / library versions: unchanged (SwiftTerm 1.99.0, GRDB.swift 7.11.1, ADR-011 pins).

## Implemented

- **Core (`AIDeskCore/Git/`).** `GitTool`: the `git` executable (Homebrew first, then `/usr/bin/git`), every command one argument vector with `--no-optional-locks --literal-pathspecs -c core.quotepath=false -c color.ui=false -c core.fsmonitor=false -c core.pager=cat`, an environment built by the app (`PATH`, `HOME`, `LANG`/`LC_ALL`, `GIT_OPTIONAL_LOCKS=0`, `GIT_TERMINAL_PROMPT=0`, pagers off; never `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE` or any variable of the app's own environment), through `ProcessRunner` (own process group, timeout, output read up to a limit — `ProcessRunner` got `outputLimit`), an observer for the tests and the counters. `GitLocation` (`rev-parse --path-format=absolute`; main work tree / linked worktree; `HEAD` read from the file), `GitDotEntry` (the nearest `.git` folder or `gitdir:` file: no `.git` above → no process). `GitStatus.parse(porcelainV2:)` (`-z`, every record kind, objects for the size checks, a limit of 10 000 with the rest counted), `GitChangeGroup` (conflicts, staged, unstaged, untracked), `GitWorktree.parse(porcelainZ:)`. `GitDiffParser` (unified diff to hunks and numbered lines; rename, new / deleted, binary, mode, C-quoted names, CRLF, "No newline", a line limit). `CommandLineGit: GitService`: location, status, the diff of one change in one group (`--cached -M` with the old path, the work tree, `--ours` for a conflict, `--no-index /dev/null` for an untracked file; sizes first with `cat-file -s` and the file's size: above 4 MB not diffed; output ≤ 16 MB; ≤ 30 000 lines), the worktree list, local branches, the facts for `WorktreeChecks` (`for-each-ref`, `check-ref-format --branch`, `rev-parse --verify --end-of-options <base>^{commit}`), `createWorktree` (checks again, then `git worktree add [-b <new>] <absolute path> <branch|base>`, never `--force` / `-B`). `WorktreeChecks` (path not absolute, a file, not empty, already registered even if missing; branch missing / checked out elsewhere / already existing / invalid; base missing) and `WorktreeAttachRefusal` (no Git, not the top folder, another repository, the project's own folder). `AIDeskTestSupport.GitFixture`.
- **App.** `AppModel.workspaces` (every workspace of every project, restored from the store; the shared one made when a project is first shown or gets a session), `newSession(_:in:workspace:)` and `addResolvedSession(…workspace:)` start a session in a worktree's folder; ⌘T stays in the current tab's environment. `FilesContext` takes the session's workspace kind and folder ("Worktree · <folder>"). `WorkspaceGit` (`Git/`): the Git state of a shown workspace — probe (at once without a process when the folder is gone or has no `.git`), `HEAD` from its file on a watcher report, the status only while `wantsStatus` (Changes tab or a diff), debounced 0.4 s and throttled to one per max(2 s, 10 × last duration), one at a time, stale otherwise; folder missing / no repository / another repository / Git missing / failed states; properties set only when they change. `AppModel+Git`: only the shown workspace follows the watcher; the previous one stops; the workspace record follows the branch, the common directory and the availability (saved); an open diff reloads once per new status; `showChanges`, `openDiff`, `closeDiff`, `openChangedFile`; worktrees: candidates from `git worktree list`, `attachWorktree`, `createWorktree`, live refusals, local branches, environment names for menus and the session search. `GitCommandCounter` (side panel "git", perf-git). UI: the side panel's Changes tab (`ChangesPanel`), the editor island's one diff tab per workspace (`DocumentStore.diffs`, `DiffTab`, `DiffPane` with notes, `DiffTextView`: an `NSTextView` with row backgrounds and a two-column gutter, both sides of a hunk highlighted separately, a PHP side after an opening tag), the top bar's environment chip, folder and branch, "+ Session" with the worktrees and New Session in Worktree…, `WorktreeSheet`, File → New Session in Worktree…, View → Show Changes, the session popup's environment and worktree search. Design: `DESIGN-SYSTEM.md` "Git changes and diff" (4 diff and 6 file status colours from the Islands schemes at `cc8a0a8`, both themes), `DesignTokens`, `DesignTokensTests`.
- **Tests and tools.** Core `GitTests` (31), app `GitWorkspaceTests` (9), `GitWatcherTests` (1), `DiffRowsTests` (2), `DesignTokensTests` (+1), `SnapshotTests.gitChangesAndDiff` (opt-in), `GitUITests` + `GitUITestsDark` (2 tests each: changes, diff and a new worktree; attach, refusals and a deleted worktree; need Automation Mode); `Scripts/perf-git.sh` with `Diagnostics/PerfGit.swift` (`--perf-git`, `--perf-repos`).
- **Contract changes (recorded here, as `app/AGENTS.md` asks).** `GitService` is now `location(of:)`, `status(of:limit:)`, `diff(of:in:at:limits:)`, `worktrees(of:)`, `localBranches(of:)`, `facts(for:in:)`, `createWorktree(_:in:)` with typed `GitProblem` / `WorktreeCreationError`; `GitChange` has HEAD / index objects and a submodule flag, `GitStatus` a `GitHead`, unborn, upstream, ahead / behind and omitted changes, `GitWorktree` its flags; `ProcessRunner.run` takes `outputLimit` and its result has `outputTruncated` (error output is read up to 64 KiB); `AppModel.init` takes `gitTool:` (default `GitTool.locate()`); `newSession` and `addResolvedSession` take `workspace:`; `SidePanelTab.changes`; `--side-panel changes`.

## Not implemented

- No commit, stage, discard, stash or push from the UI (user decision), no `git worktree remove` / `prune`, no removal of an attached worktree from AIDesk's list (its sessions are bound to it; RISKS Q11), no "move to a new path" for a moved worktree (attach it again as a new environment).
- No word-level (inner) highlighting inside changed lines and no side-by-side view; the unified diff marks a modified block in the gutter only.
- A worktree without a session is not shown by itself: attaching or creating one starts a session in it (the sheet's agent).
- `.gitignore` still does not dim tree entries (the generated folders stay a fixed list).
- The status of a much larger repository than 40 000 files while an agent works costs Git about one status per 2 s or ten times its duration (perf-git); measured at scale in 09.
- The project's shared folder may itself be a linked worktree or a subfolder of a repository: it works (status of the whole work tree, paths relative to its top), but the header names it "Shared folder".

## Decisions

- **Question of the phase, answered by the user (2026-10-20): no commit from the UI.** Only the list of changes and the diff; the agents or the user commit in the terminal. Recorded in `PRODUCT.md` (open decision → decided), `RISKS.md` (questions list), `UX.md` and `phases/07-git-worktrees.md` (07.10). The app never changes the Git state (no stage, commit, push, checkout, reset, stash, fetch, gc), except creating or attaching a worktree by the user's explicit action (07.4).
- The user's constraints for this phase (2026-10-20): agents work in the user's repositories at the same time, so every Git read runs without optional locks (`--no-optional-locks`, `GIT_OPTIONAL_LOCKS=0`) and never takes `index.lock`; commands through a safe argv with the absolute path of `git` and without the inherited `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE` and other Git variables. The diff is built on `DesignTokens`, the Islands components and the phase 06 highlighting (ADR-011); the colours of added, modified and deleted lines are the `DIFF_*` keys of the Islands editor schemes at `intellij-community` `cc8a0a8`, added as a table to `DESIGN-SYSTEM.md` and checked by the token test, both themes. Tests only on temporary fixture repositories; the user's real repositories are read only in the manual check. The manual checks are marked done only after the user confirms. perf-smoke on the same main screen as the phase 06 row (20% threshold), plus a large repository's status and diff, the Git refresh rate while an agent works and no background load from closed projects.
- Routine decisions of the agent: Homebrew Git first (what the user's terminal finds), `core.fsmonitor=false` (no monitor daemon started by the app), the IDE's unified viewer colouring (removed lines `DIFF_DELETED`, added `DIFF_INSERTED`, a modified block's numbers `DIFF_MODIFIED`), the default new worktree folder next to the repository (`<repository>.worktrees/<branch>`, not inside it: a folder inside would be untracked in the shared folder and in its tree), one reusable diff tab per environment, the status only while looked at, throttle 2 s / 10× (measured). No ADR: no new library or architecture choice; `GitService` was a planned contract (ARCHITECTURE).

## Checks

`validation/07-git-worktrees.md`: T01, T03, T05–T09, T11 PASS; T04 PASS except the phase 02 burst test that is flaky on the phase 06 code too (RISKS Q37); T10 PASS (analysed, clean A/B on 47c65c5); T02 NOT_RUN (no dependency change); T13 PASS (30 UI tests), T14 PASS. perf-smoke row fea4e67 (with the interleaved A/B series in its note). perf-git: status of 40 022 files ≈ 0.1 s; an agent writing for 30 s → 16 statuses, 0 failed `git add`; five closed projects changing → 0 Git commands. Commands:

```sh
cd app
Scripts/lint.sh
Scripts/check.sh                       # lint, core + unit, Debug, Release
Scripts/test.sh snapshots              # pictures, opt-in (git-diff-* new)
Scripts/test.sh ui                     # needs the user's Automation Mode approval
Scripts/perf-smoke.sh --phase 07 --record
Scripts/perf-git.sh
```

## Running and manual checks

Build: `cd app && Scripts/build.sh Release`; the app: `app/build/DerivedData/Build/Products/Release/AIDesk.app`. Fixture for the manual check (made by the agent, a Git home of its own; delete it any time): `/private/tmp/aidesk-fixtures/phase-07/shop é` (branch `main`: `src/BillingController.php` changed, `staged.txt` staged, `docs/new notes ü.md` untracked; a free branch `review/ünï`) and its linked worktree `/private/tmp/aidesk-fixtures/phase-07/shop é.worktrees/fix cart` (branch `fix/cart`, `config/ci.yml` changed).

Manual checks 07.13 (all done):

1. **UI tests with Automation Mode — done (T13 PASS, 2026-10-20):** the user's run passed 26 of 28; the two Git UI tests failed only at reading the branch's text from the label (fixed in the test), and passed in the rerun right after. For a later full rerun: `cd /Users/macbook/Sites/aidesk/app && Scripts/test.sh ui`, approve the prompt, do not use the Mac for about 5 minutes; expected "Executed 28 tests, with 0 failures" (the 26 of phases 02–06 and `GitUITests` / `GitUITestsDark`). Only the new two: `xcodebuild test -project AIDesk.xcodeproj -scheme AIDesk -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData -skipPackagePluginValidation -only-testing:AIDeskUITests/GitUITests -only-testing:AIDeskUITests/GitUITestsDark 2>&1 | grep -E 'Executed|error:' | tail -4`.
2. **A real repository, read-only, in the Release app from Finder — done (2026-10-20):** the user's "done" with no remark; the agent's read-only snapshots before and after (`git --no-optional-locks status --porcelain=v1` the same, `.git/index` mtime 10:47:08 and size the same, no `index.lock`, branch and worktree list the same). For a rerun: Quit any AIDesk. `open -R app/build/DerivedData/Build/Products/Release/AIDesk.app`, double-click it. Choose one of your Git projects (a session there may be busy with an agent). Expected: the top bar shows the folder and its branch; View → Show Changes (or the side panel's Changes tab) lists Staged / Changes / Untracked as `git status` in a terminal does; a click on a change opens "<file> · Changes" in the editor with removed lines grey and added green (both themes via View → Appearance); nothing changes in Git: compare `git status --porcelain=v1` and `ls -l .git/index` before and after; the agents' own `git add` / `git commit` keep working meanwhile (no "index.lock exists"). Do not use New Session in Worktree… in a real repository.
3. **Worktrees in the fixture — done as a UI test (2026-10-20):** the user's own try left no trace in the fixture (no `feature/ü-test`, `fix cart` still there) and the user asked the agent to test it; `GitUITests.testAttachRefusalsAndADeletedWorktree` covers (a), (b), (d), (e) and `testChangesDiffAndANewWorktree` covers (c), both themes, passed (T14). For a check by hand: In AIDesk "Add Project…" → `/private/tmp/aidesk-fixtures/phase-07/shop é`. (a) Changes: `staged.txt` under Staged, `BillingController.php` under Changes, `docs/new notes ü.md` under Untracked; their diffs. (b) File → New Session in Worktree… → Existing worktree → "fix cart" → Attach and Start: a shell tab in that folder; the top bar shows "Worktree · fix cart", its folder and `fix/cart`; Files and Changes show the worktree (only `config/ci.yml` changed); switching to the shared folder's tab switches all of them back. (c) Again, New worktree: Name `feature/ü-test` (from `main`), the folder fills in as `…/shop é.worktrees/feature-ü-test`; Create and Start → a session there. (d) New worktree with Existing branch `fix/cart`: the sheet says it is checked out in `…/fix cart` and Create stays off; a folder that is not empty is refused too. (e) In a terminal: `rm -rf "/private/tmp/aidesk-fixtures/phase-07/shop é.worktrees/fix cart"`, then show its tab: the Changes tab says "The folder is gone … Nothing is recreated", "+ Session" shows it as "folder not found", the session stays, nothing recreates the folder. `git -C "/private/tmp/aidesk-fixtures/phase-07/shop é" worktree list` shows only what you did.
4. **perf-smoke clean A/B — done (2026-10-20, 11:00–11:12, T10):** row 47c65c5; against 5fe194a run right after: RSS 0%, CPU −10%, switch p95 +7%. The scratch worktree is removed. For a rerun: tell the agent when the Mac can stay idle; it runs `Scripts/perf-smoke.sh --phase 07 --record` and the same on the phase 06 code (`scratchpad/base-5fe194a`) one after the other, then removes that scratch worktree.
5. Reply "ok" per step, or what differed.

## Next actions

None in this phase. The branch `phase-07` is local, not pushed: the user pushes it and opens the PR. Next ready phase: 08 (needs 04, 05); 09 needs 07 and 08.

## Completion criteria

- [x] The session / tree / editor / diff show one environment — app `GitWorkspaceTests` (T05), `GitUITests` attach and tab switch in both themes (T13, T14 step 3); the header, Files and Changes follow the current tab.
- [x] Create / attach are safe and support paths with Unicode / spaces — core `WorktreeChecksTests`, `WorktreeCreationTests` (`.git` byte for byte the same after every refusal, no `--force` / `-B`; T03), `GitUITests` (a new worktree; attach of `fix cart ü`; checked-out branch and a folder that is not empty refused; a deleted folder not recreated).
- [x] Diff viewing does not change the Git state — core `GitReadOnlyTests`, `aStatusTakesNoLockAndNeverRewritesTheIndex` (T03); `GitUITests` (`git status` the same); the user's real repository before / after (T14 step 2).
- [x] The service creates no constant load on closed projects — perf-git: five closed projects changing → 0 Git commands, 0 reports, app CPU 0.76% (T11); `GitWatcherTests` (T05).
