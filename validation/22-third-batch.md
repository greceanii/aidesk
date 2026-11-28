# Phase 22 — the third batch (1.1.1): validation

Date: 2026-11-27. macOS 27.2 (26B123), Apple M2 Pro, 32 GB; screens: the built-in Retina display (main) and two more. Xcode 27.2 (27B52), Swift 6.4.2. Branch `phase-22` from `plan-22` 309bc42 (over `origin/main` c1e9091); build **1.1.1 (15)**. Claude Code 2.1.332, Codex CLI 0.172.0 (not run in this phase), SwiftTerm 1.99.0. The handoff: [`handoffs/22-third-batch.md`](../handoffs/22-third-batch.md). Raw files stay local in `validation/22-third-batch/raw/` (ignored by Git).

## The defects and features and their proof

The user's choices on the boards (2026-11-26) are in the handoff's "Decisions". The look of each is the user's, in build 15 (below).

| Item | Done | Tests |
|---|---|---|
| F37 a menu jumps when a submenu opens or closes | Fixed (d3e2873): the content is drawn from the corner the panel keeps, not centred in the old frame until the resize | `PopupSizingTests`, `IslandMenuTests` |
| F39 a long suggested command under ▶ | Fixed (6beb00f): the click reads up to 80 rows back, so a wrapped command keeps its `!`; typed in pieces | `SuggestedCommandTests` 18, `SuggestedCommandsTests` 9 (the two new ones failed on the old code) |
| F41 freeze on Copy Path / Reference | **Not reproduced** (10ac384 adds the measurement): 108 006 files in Git, 7–33 ms a step, longest stall 23 ms; not seen again on the user's work Mac. Skipped by the user's agreement (2026-11-27); KNOWN-ISSUES has the `sample` to take if it returns | `perf-files.sh --large --git` |
| F42 a session in History keeps its group | Fixed (ded7302, 2c3b312) | `TabGroupAppTests` 5 (one across a restart) |
| Sidebar project icons in one column (the user, 2026-11-26) | 35cba23 | build; the look by the user |
| F38 pictures and SVG in the editor (as the boards) | a0b5623: ImageIO off the main thread, a reduced copy over 16 000 px or 256 MB, Fit / zoom, the first frame of an animation; SVG Code / Split / Preview after `SVGSanitizer` | core `ImageFilesTests` 7, app `ImageViewerTests` 8, snapshot `images` |
| F40 groups of projects made and ordered in the app (as the boards) | 90b20b3: New Group…, rename, delete, drag projects and groups; setting row `projectGroups` | core `ProjectGroupsTests` 5, app `ProjectGroupAppTests` 2, snapshot `projectGroups` |
| F43 Projects / In Work (variant A, the star) | 50a5a5b: ☆ / ★ on the row, the project menu, ⌃⌘1 / ⌃⌘2; setting row `inWork` | core `InWorkTests` 2, app `InWorkAppTests` 2, snapshot `inWork` |
| F44 many groups and tabs (E1 behind a button) | c84b6f4, d79d8af: Tab Overview from the strip's button, the Window menu, a tab's menu and ⇧⌘\ | core `TabOverviewTests` 3, app `TabOverviewAppTests`, snapshot `tabOverview` (11 groups, 42 tabs) |

The database: build 15 adds two settings rows (`projectGroups`, `inWork`) to the settings table — no new table, no migration, no new schema version; build 14 still opens it. Copying the data folder before the first launch is still advised (`USER-GUIDE.md`).

## perf-scale batch3 (the strip with 40+ tabs, Tab Overview, a large picture)

`Scripts/perf-scale.sh batch3` (added in this phase; Release, started like Finder on its own data folder, the window shown on the built-in display): 11 groups of 4 record tabs and one live silent shell; the warm-up 20 s, samples 30 s. Two runs: 09:49 (load 7.7, before d79d8af) and 10:02 (load 6.7, at d79d8af).

| Measurement | 09:49 | 10:02 | Budget |
|---|---|---|---|
| Strip idle: app CPU, wakeups, worst main-thread lateness | 0.04%, 0.4/s, 1.3 ms | 0.01%, 0.4/s, 1.9 ms | ≤ 0.2%, ≤ 100 ms |
| 20 tab switches p50 / p95 | 16 / 46.5 ms | 16 / 77.6 ms | near switch p95 ≤ 100 ms |
| Tab Overview opened 10 times: p50 / max | 138.8 / 177 ms | 132.8 / 183.5 ms | — |
| Main thread during the openings: worst / pauses over 100 ms | 247 ms / 10 | 173 ms / 10 | stall ≤ 100 ms |
| Tab Overview left open: CPU, worst lateness, footprint | 0.02%, 1.6 ms, 111 MB | 0.02%, 1.9 ms, 112 MB | |
| A 20 000 × 12 000 PNG opened: shown after | 1466 ms (a reduced copy) | 1459 ms | — |
| Main thread while it decodes: worst | 78 ms | 73 ms | ≤ 100 ms |
| Footprint before / after the picture / idle with it | 112 / 254 / 176 MB | 109 / 251 / 176 MB | |

- **Tab Overview's opening is over the 100 ms stall budget**: one pause of 130–180 ms per opening with 44 tabs; nothing while it is open or closed. A `sample` of a hosted test opening the sheet 200 times: the time is SwiftUI's layout and attribute-graph update of the 44 rows and 11 group menus; no function of AIDesk stands out (the rows' bodies, `tabOverview(of:)` and the layout together are a few percent). Tried and measured: a `LazyVStack` and plain stacks instead of the `Grid` (no change: every column is on screen), without the rows' hover and tooltip (no change). Kept: the sheet's layer as its own view (d79d8af), so showing it no longer updates the workspace (worst 247 → 173 ms). Recorded in `KNOWN-ISSUES.md` as a limit of 1.1.1.
- The picture: decoded off the main thread; the 720 MB decoded size becomes a reduced copy of 4 096 px; the footprint holds 176 MB with it shown.
- 10:02's idle worst lateness of 58 ms with the picture shown and its switch p95 of 77.6 ms are the Mac's (09:49: 1 ms and 46.5 ms, the same code there).

JSON: `raw/batch3-20261127-094938.json`, `raw/batch3-20261127-100210.json`.

## Perf-smoke

`Scripts/perf-smoke.sh`'s profile v2 as an interleaved A/B (the Mac in the user's use, load 3.8–8): A = `origin/main` c1e9091 (1.1.0 (14), a `git archive` copy built apart in the scratchpad; its script given the commit by hand, the copy has no `.git`), B = d79d8af. 10:06–11:04; the four A runs of the first pass stopped at once on that missing `.git` and were run again (A1–A4 here). The JSON and logs of all ten: `raw/perf-smoke-ab/`.

| Run | Window key | Footprint MB | Idle CPU % | Switch p50 / p95 ms | 5 busy agents during % | Load |
|---|---|---|---|---|---|---|
| B1 | no | 127.2 | 11.45 | 39.8 / 48.2 | 7.5 | 4.9 |
| B2 | yes | 128.1 | 9.73 | 23.9 / 29.2 | 5.9 | 4.3 |
| B3 (the row) | yes | 126.9 | 10.39 | 23.4 / 34.5 | 5.6 | 3.9 |
| B4 | yes | 126.8 | 10.20 | 22.9 / 36.3 | 7.1 | 4.8 |
| A1 | yes | 126.1 | 9.86 | 25.1 / 32.5 | 10.9 | 5.7 |
| B5 | no | 126.9 | 11.48 | 39.1 / 43.7 | 7.8 | 8.0 |
| A2 | yes | 126.4 | 10.00 | 22.6 / 36.1 | 5.6 | 4.4 |
| A3 | yes | 126.4 | 9.58 | 23.1 / 32.7 | 5.5 | 3.8 |
| B6 | no | 126.6 | 11.70 | 41.4 / 54.6 | 7.5 | 4.5 |
| A4 | yes | 125.0 | 9.82 | 22.8 / 29.1 | 7.7 | 4.3 |

- B1, B5 and B6 ran with another app in front (the window not key): idle CPU 11.5–11.7% and switch p50 ~40 ms; every A run had the window key. Compared alike, B2–B4 against A1–A4: footprint 127.3 against 126.0 MB (+1%), idle CPU 10.11 against 9.82% (+0.29 points, +3%), switch p95 29–36 ms on both sides. **No regression; no new constant idle CPU.**
- Large output (1 000 000 lines, a hidden run): B 4.69–4.98 s, A 4.73–5.72 s; lost 0 bytes in every run.
- Against the phase 21 row 8394da6: idle CPU 10.39 against 8.59%, footprint 126.9 against 121.5 MB — the A side (phase 21's code) gives the same today (9.58–10.00%, 125–126 MB): the Mac's state, not this phase. The row is recorded in `validation/perf-smoke.md` (B3).

## The build

`app/build/AIDesk-beta-d79d8af.zip`, build **1.1.1 (15)**, 9 489 810 bytes, SHA-256 `052eff18ee764effa447d98ac14da2e13e62047efe31213d127569bdecd82da7`; the Release app of perf-smoke's B6 on the tree committed as d79d8af; `ditto -c -k --norsrc --noextattr --keepParent`; `codesign --verify --deep --strict` passes on the app and on a copy unpacked with `ditto -x -k`, whose `Info.plist` says 1.1.1 / 15 (ad-hoc signature, as the earlier beta zips).

After the fixes of PR 26's reviews: `app/build/AIDesk-beta-7d35f30.zip`, build **1.1.1 (16)**, 9 493 920 bytes, SHA-256 `2c886929fb732b7f9b2efbed18b56037f5ef894b2ce6271149055ed7c9c32cfe`; the same steps; `codesign --verify --deep --strict` passes on the app and on the unpacked copy, no `._*` entries. `Scripts/check.sh` before it (17:38–17:41): lint clean; core 451 tests; unit 424 tests, 1 failed: `PopupSizingTests.thePopupsSearchFieldHasTheFocus` under the full run's load (load average 10), which passed alone right after on d79d8af and on this tree. No database migration.

## Checks

| Check | Result |
|---|---|
| `Scripts/check.sh` (09:40–09:46) | Lint clean, layering and design tokens clean; core 448 tests (7 + 14 + 28 + 399); unit 423 tests in 75 suites, 1 failed: `HostileTerminalTests` (the known one under a full run's load; passes alone, `raw/hostile-22.log`). Debug and Release then built apart, no compiler warnings (the profile file's name clash fixed first). Log: `raw/check-22.log` |
| Lint, core and unit at the end (d79d8af) | PASS (11:10–11:13): `swift format lint` no findings, layering and tokens clean; core 448 tests; unit **423 tests in 75 suites passed**. Log: `raw/final-22.log` |
| UI tests (`Scripts/test.sh ui`) | After the review fixes of PR 26 (598aaad, with `Phase22UITests` new), Automation Mode approved by the user, 2026-11-27 17:04–17:26: **37 of 47**. The 10 failures: the drags (`IslandsUITests` gaps and top bar, `ReorderUITests` both themes) and the popup's keyboard focus (`TabsUITests` Escape and project switch, both themes), the classes of RISKS Q50; and 4 with "Failed to get screenshot: Image creation failed" (`Phase22UITests` pictures and `HostileRepositoryUITests`, both themes) while the window opened on an external screen at y −712 … −826. Run alone after it: `Phase22UITests` Tab Overview (F44, ⌘⌫ then ↩) and the Illustrator SVG (F38) **passed in both themes**; the two pictures (F38) **passed in both themes at 17:00** with the window on the built-in screen, and failed the screenshot at 17:27 on the external one. The drop into an empty Pinned (F40) has no UI test: the drag did nothing, as `ReorderUITests` did with the fix taken out (Q50) |
| Snapshots of the new views | `SnapshotTests` `images`, `projectGroups`, `inWork`, `tabOverview` in both themes, looked at against the boards; `tabOverview` again after d79d8af (the same) |
| Real CLIs | Not run in this phase |
| Global configuration | `~/.codex/hooks.json`, `~/.codex/config.toml`, `~/.gitconfig` the same from 09:50 to the end of 22.10 (`raw/config-checksums-22.10.txt`). `~/.claude/settings.json` differs from phase 21's value: changed 2026-11-27 09:26, before these checks; no command of this phase writes there (Claude Code's own and its plugins' file); the same from 09:50 to the end. `~/.zshrc` differs from phase 21's: the user's file, not touched here |
| The user's data | Not read or written by any test: temporary data folders and in-memory or temporary SQLite stores |
| Artifacts (ADR-012) | **Republished 2026-11-28** (`design/README.md`, "Publishing"). Before: both read back (`same_files.py`) — the system differed only in `tokens.json`, equal to the repository's 9ba6434 (before `tab-group-chip-text`, 353d396); the prototype only in `canvas.json`, equal to 7f3b615, and the ten boards missing (F29.3 `Feature-Tab-Group-Selected` and the nine `Batch3-*`) — no page edits to take in. `tokens_css.py` on 9ba6434's `tokens.json` gave the published `ds/aidesk/tokens.css` byte for byte. Sent, never `force`: system `project/tokens.json` → version 31, `1795870849-2718` (the index not sent: the type now asks for it only when its own keys change; the first try was refused because the type's files had changed since the listing, read again, nothing of `project/` had changed); prototype `canvas.json`, the ten boards, `ds/aidesk/tokens.json` and the generated `tokens.css` → version 40, `1795870888-064d`. After: the sent files read back and `same_files.py` — system 99 / 99, prototype 97 / 97, **0 differences**; `ds/aidesk/` equal to `design/system/tokens.json` and the generated CSS |

## The user's look at build 16

2026-11-27: the user tried build 16 (`AIDesk-beta-7d35f30.zip`, the fixes of PR 26's reviews over build 15) and found nothing wrong ("вроде пока все ок"), and asked to merge. Not confirmed by name: the drop into an empty Pinned or Projects (F40), which no UI test can drive on this Mac (Q50).

## Limitations

- Tab Overview's opening (above): over the stall budget with 40+ tabs; accepted for 1.1.1 pending the user's view.
- F41 not reproduced: no fix; the `sample` instructions stand.
- The drags of F40 and F43, the star's hover and the overview's keys and VoiceOver: only in the running app, by the user and the UI tests.
- HEIC / TIFF / BMP / ICO reach ImageIO without a test each.
