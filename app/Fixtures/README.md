# Fixtures

Deterministic test programs. They need no network, model, API key or user sources, and they exit or are killed by the test that started them (`AIDeskTestSupport.FixtureProcessRunner`). Every zsh here runs with `-f`, so the user's shell startup files (`~/.zshenv` and the rest) never change what a fixture does.

| File | What it does |
|---|---|
| `exit-with.sh <code>` | Prints `EXIT <code>` and exits with that code |
| `print-context.sh` | Prints the working directory, PATH, `FIXTURE_VALUE` and whether `TMPDIR` was inherited |
| `spawn-tree.sh [--wait]` | Starts a child and a grandchild in its process group; without `--wait` exits and leaves them behind |

Phase 02 adds the PTY fixtures (input, Unicode, alternate screen, resize, burst, OSC / BEL, a process in its own group); the verified versions are in `experiments/phase-00/fixtures/`.
