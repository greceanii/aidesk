# ADR-006 — Minimum macOS, CPU architectures, distribution and sandbox

Date: 2026-10-13, confirmed 2026-10-14
Status: accepted 2026-10-14 (phase 01) for the platform: macOS 15.0, arm64 only, no App Sandbox, a local ad-hoc build. The distribution channel, signing and entitlements are finalized in phase 12 (12.2).
Phase: 00, 01

## Context and requirement

A personal app for one Mac: Apple M2 Pro, macOS 15.7.4. Arbitrary shells, PTYs, access to any project directories and launching the installed CLIs. Xcode 26.3, Swift 6.2.4, SDK 26.2.

## Options

- Minimum macOS 14 / 15 / 26. SwiftTerm 1.99.0 requires macOS 11+, the spike uses `.macOS(.v14)`. The target Mac runs 15.7; macOS 26 is not installed on it.
- arm64 or universal. The user has no Intel machines; universal doubles the build and test time.
- App Sandbox: incompatible with arbitrary shells and access to any projects without security-scoped bookmarks for every directory and temporary exceptions; launching `~/.local/bin/claude` and `/opt/homebrew/bin/codex` from the sandbox is not supported.

## Decision

- Deployment target **macOS 15.0**, **arm64** only.
- **No App Sandbox.** A local build with an ad-hoc signature for personal use (like the spike). Hardened Runtime, Developer ID, notarization, updater — phase 12, per the chosen channel.
- The app does not rely on the environment PATH: from Finder it is `/usr/bin:/bin:/usr/sbin:/sbin`, there is no LANG, cwd is `/` (verified by a real launch from Finder). The launch profile sets PATH, LANG and the absolute CLI paths (`CLI-INTEGRATION.md`, 00.11).

Confirmation in phase 01 (the real app project, `app/AIDesk.xcodeproj`): `MACOSX_DEPLOYMENT_TARGET = 15.0`, `ARCHS = arm64`, `ENABLE_APP_SANDBOX = NO`, `ENABLE_HARDENED_RUNTIME = NO`, ad-hoc signature (`CODE_SIGN_IDENTITY = "-"`, no team). The build gave no reason to change the decision: SDK 26.2 builds for 15.0 without warnings, SwiftTerm 1.99.0 needs macOS 11+, GRDB 7.11.1 (ADR-004) macOS 10.15+, and `Synchronization.Mutex` (used in `AIDeskTestSupport`, a candidate for the runtime of phase 02) needs macOS 15. The Debug and Release builds keep the `get-task-allow` entitlement that Xcode adds to an ad-hoc signature: it lets Instruments attach to the Release build for the measurements of phases 02–09; a distributed build (phase 12) drops it.

## Evidence

`validation/00-feasibility.md`, 00.1 and 00.11; the spike `experiments/phase-00/` (macOS 14+ in Package.swift, works on 15.7.4). `validation/01-foundation.md`, 01.3 and 01.9: `vtool -show-build` — `minos 15.0`, `sdk 26.2`; `lipo -archs` — `arm64`; `codesign -dvv` — `Signature=adhoc`; `codesign -d --entitlements -` — no `com.apple.security.app-sandbox`.

## Affected contracts

Phase 01 (01.3 deployment target, build scheme), phase 12 (distribution channel), `STATUS.md`.

## Revision conditions

A second Mac appears (Intel or older than macOS 15); a requirement to distribute the app to other people; the target Mac moves to macOS 26 with APIs worth raising the minimum for.

The user's decision (2026-10-30): an Intel build is wanted, but only at the very end, after every other change — phase 19 (`phases/19-intel-build.md`), which revises the architectures here. Until then arm64 only.
