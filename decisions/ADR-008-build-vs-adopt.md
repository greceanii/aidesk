# ADR-008 — Own app / fork / ready-made product

Date: 2026-10-13
Status: accepted 2026-10-13 — own app
Phase: 00

## Context and requirement

The user keeps 5+ projects, each with 3–6 Claude / Codex terminals in PhpStorm windows; the main difficulty is figuring out which agent is waiting for a reply. Requirements R01–R12 (`PRODUCT.md`). Before 23–40 days of own development, check whether a ready-made product solves the task (risk Q16).

## Options

The detailed "requirement → yes / partly / no" table and the measurements — `validation/00-feasibility.md`, section 00.2.

1. **The ready-made product cmux 0.65.1** (GPL-3.0, free, native Swift/AppKit + libghostty). Solves the main pain (waiting rings and badges, a notification panel, ⌘⇧U), real terminals, a file tree, search, diff, layout restore and agent resume, per-session Claude hooks through a wrapper. The layout is close to the mockup: projects on the left, horizontal tabs in a pane, files on the right. Gaps and risks: no dates / task history (R10); a shared folder exists, there is no separate worktree model (R09 partly); tab overflow is not described (R05); for Codex hooks it uses `--dangerously-bypass-hook-trust`; PostHog telemetry; on the first launch it installs a Computer Use helper by itself; a stable idle CPU was not measured (≈25% of a core with the welcome window with a video open). A very wide set of unneeded features (cloud, iOS, browser).
2. **A fork of cmux.** The license allows it (GPL for personal use without restrictions). But ~2,700 Swift files in `Sources/`, a libghostty build on Zig, daily upstream releases: the cost of maintaining a fork is higher than the cost of a small own app, and our quality rules cannot be applied to someone else's code. Not recommended.
3. **Conductor / Superset.** Every project workspace is a separate worktree (contradicts R09 "shared folder"); Conductor — a chat instead of a terminal (R06) and closed source; Superset — Electron (R01 / R11), installs hooks into the global agent config (contradicts rule 12 of `AGENTS.md`), needs an account. Not recommended.
4. **Own app** (the current plan 01–11, 23–40 days of agent work). Full control over the layout, dates, resources and hooks without global changes; verified cmux solutions can be borrowed (a wrapper with `--session-id` / `--settings`, OSC 9/99/777, a socket only for own processes).

## Decision

Agent recommendation: **before phase 01 the user tries cmux on real projects for 1–2 working days** (reversible, free). Trial checklist: (a) is it visible within a second which agent is waiting for a reply, across all projects; (b) is the tab row acceptable with 6+ sessions per project; (c) are the tree / file view / diff enough; (d) are task dates needed (R10); (e) idle CPU / RAM in Activity Monitor under the usual load. If the gaps are not critical — choose cmux and stop development; if they are critical — own app. Fork, Conductor, Superset — not recommended.



**User decision (2026-10-13): own app (option 4).** The cmux trial is not carried out; phases 01–12 stay as planned. Verified solutions are borrowed from cmux: a wrapper / argv with per-launch `--session-id` and `--settings`, OSC 9/99/777 as terminal signals, an event socket only for the app's processes.

## Evidence

`validation/00-feasibility.md` (00.2): READMEs, sources and documentation of cmux / Conductor / Superset as of 2026-10-13; a trial launch of cmux v0.65.1 with RSS / CPU measurement and a checksum check of the global configs.

## Affected contracts

If cmux is chosen: `ROADMAP.md`, `STATUS.md` (phases 01–12 → DEFERRED / revision), `PRODUCT.md`. If the own app is chosen: no plan changes; `ARCHITECTURE.md` is extended with the borrowed solutions (ADR-005).

## Revision conditions

cmux gains dates / task history and a stable low idle; or cmux drops the GPL; or own development turns out worse than the ROADMAP estimate by more than a factor of two.
