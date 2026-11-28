# AIDesk design

The design of AIDesk (phase 15, [ADR-012](../decisions/ADR-012-product-design.md)): the design system and the prototype, kept here and published as two private claude.ai artifacts. This folder is the source of truth; the artifacts are views of it.

| Folder | What | Artifact |
|---|---|---|
| `INVENTORY.md` | Screens, states, components and tokens of the app at the start of phase 15 | — |
| `system/` | The design system in the Design System type's layout (the artifact's `project/` folder) | "AIDesk" — https://claude.ai/artifact/HQsBh7Axitjek3AM5r1mak |
| `prototype/` | The prototype canvas in the Design type's layout (the artifact's `project/` folder, without the installed copy of the system `ds/`) | "AIDesk — prototype" — https://claude.ai/artifact/W6R4QiBFGVRPx15Cj4VBRQ |
| `scripts/` | `contrast.py` (contrast of every pair the token notes name), `same_files.py` (repository against a read-back), `tokens_css.py` (the generated `tokens.css` for publishing and local previews), `directions.py` (the direction boards of 15.3), `proposals.py` (the boards of phase 11's list), `requests.py` (the boards and proposed cards of phase 16) | — |

The artifacts are private to the user's account; they are not shared or pinned.

## Publishing

The artifact keeps its files under `project/`, this folder does not. A publish copies the folder into a scratch folder with that level and sends from there:

1. Before changing anything here, read the artifact's files back (Artifact `read` with `paths` and an `out_dir`) and compare: `python3 design/scripts/same_files.py design/prototype <out_dir>/project`. A difference is the user's own edit on the page: take it into the repository with its own commit, or ask the user.
2. Change the files here and commit.
3. Copy into a scratch folder: `<scratch>/prototype/project/` ← `design/prototype/*` (the same for `system/`). The system is sent without `tokens.css` (its page compiles it); the prototype's installed copy `project/ds/aidesk/` gets the system's files and a `tokens.css` from `tokens_css.py`. A file with an extension the service does not serve (`index.d.ts`) goes with `contentType` `text/plain`.
4. Publish with `root` = `<scratch>/prototype`, `file_path` = `<scratch>/prototype/project/canvas.json`, `files` = the changed files by their `project/…` paths. The system: `file_path` = one changed file; its index `project/design-system.json` goes only when one of its own keys changes (title, libraries, an asset record), in the last call (the type's instructions since 2026-11; phase 22). Never `force`: a refused publish means a newer version is there; go back to step 1.
5. Read the published files back and run `same_files.py` again; record the version id in the handoff.

Files the types generate (`tokens.css`, `api/`, `manifest.json`) and the installed system copy (`prototype/ds/`) are not kept here.
