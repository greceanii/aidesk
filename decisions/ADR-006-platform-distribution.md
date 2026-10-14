# ADR-006 — Minimum macOS, CPU architectures, distribution and sandbox

Date: 2026-10-13
Status: proposed (preliminary after phase 00; confirmed in 01, the distribution channel — in 12)
Phase: 00

## Context and requirement

A personal app for one Mac: Apple M2 Pro, macOS 15.7.4. Arbitrary shells, PTYs, access to any project directories and launching the installed CLIs. Xcode 26.3, Swift 6.2.4, SDK 26.2.

## Options

- Minimum macOS 14 / 15 / 26. SwiftTerm 1.99.0 requires macOS 11+, the spike uses `.macOS(.v14)`. The target Mac runs 15.7; macOS 26 is not installed on it.
- arm64 or universal. The user has no Intel machines; universal doubles the build and test time.
- App Sandbox: incompatible with arbitrary shells and access to any projects without security-scoped bookmarks for every directory and temporary exceptions; launching `~/.local/bin/claude` and `/opt/homebrew/bin/codex` from the sandbox is not supported.

## Decision (preliminary)

- Deployment target **macOS 15.0**, **arm64** only.
- **No App Sandbox.** A local build with an ad-hoc signature for personal use (like the spike). Hardened Runtime, Developer ID, notarization, updater — phase 12, per the chosen channel.
- The app does not rely on the environment PATH: from Finder it is `/usr/bin:/bin:/usr/sbin:/sbin`, there is no LANG, cwd is `/` (verified by a real launch from Finder). The launch profile sets PATH, LANG and the absolute CLI paths (`CLI-INTEGRATION.md`, 00.11).

## Evidence

`validation/00-feasibility.md`, 00.1 and 00.11; the spike `experiments/phase-00/` (macOS 14+ in Package.swift, works on 15.7.4).

## Affected contracts

Phase 01 (01.3 deployment target, build scheme), phase 12 (distribution channel), `STATUS.md`.

## Revision conditions

A second Mac appears (Intel or older than macOS 15); a requirement to distribute the app to other people; the target Mac moves to macOS 26 with APIs worth raising the minimum for.
