# Contributing to AIDesk

Thank you for helping. Bug reports, small fixes and documentation changes are all welcome.

## Report a bug

First look in [KNOWN-ISSUES.md](app/docs/KNOWN-ISSUES.md): the problem may be an accepted limit of the beta.

**Do not report a vulnerability in a public issue.** Use [private vulnerability reporting](https://github.com/greceanii/aidesk/security/advisories/new) instead; [SECURITY.md](SECURITY.md) says what is in scope.

For any other bug, open an [issue](https://github.com/greceanii/aidesk/issues) with:

- what you did, what you expected and what happened instead;
- the AIDesk version, the macOS version and the Mac model;
- the version of the agent, if one is involved (`claude --version` or `codex --version`).

**Do not attach terminal recordings, the AIDesk data folder or full logs.** They can hold secrets that a program printed. Copy only the lines that matter and read them before you post. Check screenshots for private project names too.

## Suggest a change

Look in [BACKLOG.md](BACKLOG.md) first: the idea may already be there. For anything larger than a small fix, open an issue before you write code, so that we can agree on the approach. [PRODUCT.md](PRODUCT.md) describes what AIDesk is meant to be. Electron, a server and cloud sync are outside its scope.

## Build and check

You need an Apple silicon Mac and Xcode 26 or later (the packages need Swift 6.2). AIDesk runs on macOS 15 or later, but your Xcode may need a newer macOS: see [Apple's table](https://developer.apple.com/support/xcode/). The versions the project was verified with are in [BUILD.md](app/docs/BUILD.md). No Apple Developer account is needed: local builds are signed ad hoc.

```sh
git clone https://github.com/greceanii/aidesk.git
cd aidesk/app
Scripts/build.sh Debug
```

The script prints the path of the built app. The first build also downloads the Swift packages.

Before you open a pull request, run from `app/`:

```sh
Scripts/check.sh
```

It runs the lint, the Core and app unit tests, and the Debug and Release builds. If you changed the interface, also run `Scripts/test.sh ui`; macOS asks for your password or Touch ID first.

If you changed the documents of the plan, run this from the repository root:

```sh
python3 validation/validate_bundle.py
```

## Open a pull request

1. Fork the repository and create a branch from `main`.
2. Keep one topic per pull request.
3. Add or update a test when you change behaviour.
4. Say what changed, why, and which checks you ran. If you could not run one, say so.

A few rules of the code:

- Everything written is in English: code, comments, interface text and commit messages.
- Compiler warnings are errors, and `swift format lint` must have no findings.
- `AIDeskCore` does not import SwiftUI, AppKit or SwiftTerm.
- Colours, corner radii and fonts come from the design tokens ([DESIGN-SYSTEM.md](DESIGN-SYSTEM.md)).
- AIDesk does not guess an agent's state from silence and does not edit the global settings of Claude Code or Codex.

The full rules are in [AGENTS.md](AGENTS.md); its section "Outside contributions" says which of them do not apply to you. The phases in `phases/` are how the maintainer plans larger work; you do not need them for a contribution.

Pull requests written with a coding agent are fine. Read and test the result yourself before you send it.

## License

By contributing, you agree that your contribution is released under the [MIT License](LICENSE).
