# Phase 12 — Installation, signing and distribution

Effort: 2–4 days; external accounts / access separately. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

Optionally turn the local beta into a macOS build that is convenient to install and update.

## Dependencies

Hard: 11.

## Questions for the user before starting

1. Channel: only a personal local build, a private signed download or public distribution? The App Store is not implied.

## Inputs

- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [TESTING.md](../TESTING.md)
- [RISKS.md](../RISKS.md)
- [ACCEPTANCE.md](../ACCEPTANCE.md)
- [decisions/INDEX.md](../decisions/INDEX.md)

## Steps

- **12.1** Record the distribution channel from the user's answer.
- **12.2** Finalize ADR-006: macOS / CPU architectures, sandbox / access, signing entitlements and helper requirements.
- **12.3** Check existing Developer ID / certificates without printing secrets. If there are none, keep the unsigned / local workflow; do not buy or create an account on your own.
- **12.4** Versioning, a repeatable archive and .app / DMG packaging with dependency licenses.
- **12.5** Signing / notarization commands as a reviewable build pipeline. External submission / publication — only with separate authorization.
- **12.6** Update policy. For the personal version a manual update is acceptable; an updater is not mandatory.
- **12.7** Upgrade from the previous version, migrations, a rollback policy with an incompatible DB and backup.
- **12.8** A path with spaces, Finder launch, access to projects, CLI discovery, the hook command and, if there is a helper, its correct update.
- **12.9** Uninstall instructions: remove the app separately from the user history; helper stop / removal only explicitly.
- **12.10** Release notes, version / build commands and `STATUS.md`; if distribution is not needed — DEFERRED with a reason.

## Checks

- A clean install on the target Mac and launching the .app outside Xcode.
- Upgrade / rollback / backup without losing history / settings / drafts.
- Signing / notarization verification only if actually performed; otherwise NOT_RUN.
- The hook command, helper compatibility and the CLI PATH after an update, if applicable.

## Outputs

- Repeatable packaging scripts and a release checklist
- ADR-006 and an install / update / uninstall guide
- A prepared local build; an external release only with separate authorization
- `validation/12-distribution.md` and the handoff

## Completion criteria

- [ ] The distribution channel is chosen; the artifact installs and launches.
- [ ] Data is kept on update; the rollback limitations are clear.
- [ ] Licenses / entitlements are documented; a notarization that was not performed is not claimed as successful.
- [ ] The phase is DONE or explicitly DEFERRED for personal use.

Related criteria: A29.

## Out of scope

- Public publication without a direct request.
- An App Store sandbox migration as an unnoticed setting at the end of development.
