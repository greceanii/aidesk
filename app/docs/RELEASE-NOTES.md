# AIDesk release notes

## 1.1.1 (17)

The first public build: a beta, for Apple silicon and macOS 15 or later. Install, update and removal: `INSTALL.md`.

- Signed with a Developer ID, with Hardened Runtime, and notarized by Apple.
- The app is the same as build 1.1.1 (16); only the signature, the permission text for controlling other apps and the license notices are new.
- After an ad-hoc build, macOS asks for its permissions (notifications, folders) once more, because the signature changed.
- Known limits: `KNOWN-ISSUES.md`. There is no automatic update.

## 1.0.0 (7), 2026-11-02

The first build for colleagues: a beta, for Apple silicon and macOS 15 or later. Install, update and removal: `INSTALL.md`.

- Signed with a Developer ID, with Hardened Runtime. Not notarized: macOS asks you to choose Open Anyway once.
- No database migration since phase 08; builds 6 and 7 open each other's data.
- Nothing else changed in what the app does since build 6.
- Known limits: `KNOWN-ISSUES.md`. There is no automatic update.
