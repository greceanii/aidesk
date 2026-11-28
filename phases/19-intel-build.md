# Phase 19 — Intel build

Effort: 1–3 days, plus the user's checks on an Intel Mac. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Build AIDesk for Intel Macs as well: a universal app (arm64 + x86_64) that installs, launches and works on an Intel Mac with the same data, hooks and CLI integration. The user's decision (2026-10-30): the Intel build comes at the very end, after every other change, because the app may still change; until then the build stays arm64 only (ADR-006). Changed on 2026-11-21: phase 18 (scenarios) was postponed after this phase, so the Intel build comes after 22 and the Windows phase, and phase 18 is the last one.

## Dependencies

Hard: 16, 17. Also after 20, 21, 22 and the Windows phases, 23 and the ones written at its end (the user's order of 2026-11-21: 22 → Windows → 19 → 18; not listed as hard dependencies only because the bundle check wants lower numbers). Phase 18 (scenarios) now comes after this phase: the build stays universal from here on, and phase 18 keeps it so. If phase 12 is taken, this phase runs after it and repeats its packaging, signing and notarization for the universal build.

## Questions for the user before starting

1. Is a real Intel Mac available for the checks (model, macOS version)? Without one the Intel slice is checked under Rosetta only and its status is "not checked on Intel hardware".
2. One universal app (proposed) or a separate x86_64 build?
3. Minimum macOS: keep 15.0 (proposed; macOS 15 runs on Intel Macs from about 2018–2020) or lower it for older Intel Macs? Lowering is a separate assessment of the APIs in use and may add days.

## Inputs

- [decisions/ADR-006-platform-distribution.md](../decisions/ADR-006-platform-distribution.md)
- [PERFORMANCE.md](../PERFORMANCE.md), [TESTING.md](../TESTING.md), [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- `app/docs/BUILD.md`, `app/docs/USER-GUIDE.md`
- [phases/12-distribution.md](12-distribution.md) and its report, if phase 12 was taken

## Steps

- **19.1** Record the user's answers; revise ADR-006 (CPU architectures, the minimum macOS).
- **19.2** Inventory before changing the build: x86_64 support of the pinned dependencies (SwiftTerm, GRDB); architecture-specific code and assumptions (`#if arch(...)`, `sysctl` / `hw.optional`, sizes, Rosetta); hard-coded arm64 paths, first of all Homebrew (`/opt/homebrew` on Apple Silicon, `/usr/local` on Intel) in CLI discovery and the launch profile; `arch=arm64` in scripts and test destinations.
- **19.3** Build settings: the app, the bundled `aidesk-hook` and every package target universal; scripts (`check.sh`, `test.sh`, perf scripts) take the architecture as a parameter; `verify-dependencies.sh` (or a new check) asserts `lipo -archs` of the app and the hook.
- **19.4** Tests of the x86_64 slice under Rosetta on the main Mac: Core and unit tests, the hook end to end, the recovery tests; the UI suite once.
- **19.5** CLI integration on Intel: the Claude Code and Codex install locations and launch profile PATH for an Intel Mac; per-launch hooks with the x86_64 hook binary. Real-CLI tests are paid: at most one short request per provider, with the user's go.
- **19.6** On the user's Intel Mac (if available): launch from Finder, the end-to-end scenario of 11.2, perf-smoke and P-A…P-E measured; Intel budgets recorded in PERFORMANCE.md separately from the arm64 ones; a short soak (2–4 h) run by the user.
- **19.7** Packaging of the universal build (zip / DMG; if phase 12 was taken — its signing and notarization pipeline); the size difference recorded.
- **19.8** Documents (BUILD, USER-GUIDE: Intel requirements and limits), `validation/19-intel-build.md`, STATUS and the handoff.

## Checks

- `lipo -archs` shows `arm64 x86_64` for the app and `aidesk-hook`; `vtool -show-build` shows the agreed minimum macOS.
- The arm64 build has not regressed: perf-smoke on the main Mac against the latest row of the previous phase.
- The tests pass on both slices; the global CLI configuration unchanged (SHA-256 before and after).
- On the Intel Mac: the user's data, hooks and resume work as on arm64 (only if an Intel Mac was available; otherwise NOT_RUN with a reason).

## Outputs

- A universal build and the scripts to repeat it
- ADR-006 revised, Intel budgets in PERFORMANCE.md
- `validation/19-intel-build.md` and the handoff

## Completion criteria

- [ ] The app and the hook are universal; the arm64 build has no regression.
- [ ] The x86_64 slice passes the tests under Rosetta.
- [ ] Checked on a real Intel Mac, or the limitation is stated plainly in USER-GUIDE and KNOWN-ISSUES.
- [ ] The user's checks are marked done only with the user's confirmation.

## Out of scope

- The Windows version (its own phases, 23 and later; ADR-014) and a Linux version (`PRODUCT.md`, not included).
- Intel-only features or separate Intel UI.
- Lowering the minimum macOS below 15.0 unless the user chooses it in question 3.
