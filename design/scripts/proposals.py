#!/usr/bin/env python3
"""Writes the proposal boards of phase 11 (the user's list before the beta
working day, 2026-10-28) into design/prototype/ and their entries into
design/prototype/canvas.json, on the page "Proposals · phase 11". The pages
"Screens" and "Directions" are kept.

Groups:
  P1 Files tab: the project's folder as the tree's first row, New, Copy
     Path/Reference…, Rename…, Delete… (one design each).
  P2 Several repositories in one project (variants A, B, C).
  P3 Switching a branch (variants A, B, C).
  P4 More colour (variants A, B, C).
  P5 Monochrome tool icons (variants A, B, C).

The boards reuse the prototype's parts (`prototype.py`) and the design
system's components; what the system does not have yet is drawn with its
tokens and classes, and the CSS of that is in each board's helmet (`px-`).
The data are invented fixtures shaped like the user's case: a project
folder that is a linked worktree of one repository (detached) and holds two
more repositories, each a worktree on its own branch.

Usage: python3 design/scripts/proposals.py   (Python 3.9, standard library only)
"""

import importlib.util
import json
import pathlib

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("prototype", HERE / "prototype.py")
P = importlib.util.module_from_spec(spec)
spec.loader.exec_module(P)

ROOT = P.ROOT
W, H = P.W, P.H
esc = P.esc
PAGE = "proposals"

# ---------- extra CSS (tokens only, light and dark) ----------

CSS = """
.ad-root{--px-c1:#D9434B;--px-c2:#D2691C;--px-c3:#B88A00;--px-c4:#2F8F55;--px-c5:#0E8C93;--px-c6:#3369DB;--px-c7:#7550D6;--px-c8:#C93C93;
--px-php:#7550D6;--px-js:#B88A00;--px-ts:#3369DB;--px-md:#3369DB;--px-json:#D2691C;--px-css:#C93C93;--px-xml:#0E8C93;--px-claude:#D2691C;--px-codex:#0E8C93;--px-shell:#2F8F55}
.ad-root[data-theme="dark"]{--px-c1:#F0646B;--px-c2:#EE8A45;--px-c3:#D9B341;--px-c4:#55BE7C;--px-c5:#3CC2C2;--px-c6:#6A98F7;--px-c7:#A58BF5;--px-c8:#E874BA;
--px-php:#A58BF5;--px-js:#D9B341;--px-ts:#6A98F7;--px-md:#6A98F7;--px-json:#EE8A45;--px-css:#E874BA;--px-xml:#3CC2C2;--px-claude:#EE8A45;--px-codex:#3CC2C2;--px-shell:#55BE7C}
.px-sq{flex:none;width:10px;height:10px;border-radius:3px;display:inline-block}
.px-sq.is-small{width:8px;height:8px;border-radius:2px}
.px-ico{flex:none;display:block}
.px-chip{display:inline-flex;align-items:center;gap:4px;font-size:11px;line-height:14px;color:var(--text-secondary);white-space:nowrap}
.px-branch{display:inline-flex;align-items:center;gap:4px;height:24px;padding:0 8px;border-radius:var(--control-radius);color:var(--text-primary);font-size:12px}
.px-branch.is-on{background:var(--pressed-background)}
.px-pop{position:absolute;background:var(--popup-background);border:1px solid var(--popup-border);border-radius:var(--popup-radius);box-shadow:var(--shadow-popup);padding:6px 0;display:flex;flex-direction:column}
.px-pop-head{padding:4px 8px 6px}
.px-item{display:flex;align-items:center;gap:8px;height:24px;margin:0 6px;padding:0 8px;border-radius:var(--row-selection-radius);white-space:nowrap}
.px-item.is-hover{background:var(--selection-active)}
.px-item kbd{margin-left:auto;font:inherit;color:var(--text-secondary)}
.px-item .px-end{margin-left:auto;color:var(--text-secondary);font-size:11px;overflow:hidden;text-overflow:ellipsis}
.px-item .px-chev{color:var(--text-muted);margin-left:6px}
.px-sep{height:1px;margin:5px 12px;background:var(--separator)}
.px-title{padding:6px 14px 2px;font-size:11px;line-height:14px;font-weight:600;color:var(--text-muted);display:flex;align-items:center;gap:4px}
.px-muted{color:var(--text-muted)}
.px-rail{flex:none;width:36px;display:flex;flex-direction:column;align-items:center;gap:4px;padding:8px 0}
.px-rail.is-island{background:var(--island-background);border-radius:var(--island-radius)}
.px-rail-btn{width:28px;height:28px;border-radius:var(--control-radius);display:flex;align-items:center;justify-content:center;color:var(--text-muted);position:relative}
.px-rail-btn.is-on{background:var(--selection-active);color:var(--accent)}
.px-rail-btn.is-hover{background:var(--hover-background);color:var(--text-primary)}
.px-rail-dot{position:absolute;right:4px;top:4px;width:6px;height:6px;border-radius:50%;background:var(--status-warning);box-shadow:0 0 0 1.5px var(--island-background)}
.px-rail-sep{width:18px;height:1px;background:var(--separator);margin:4px 0}
.px-tip{position:absolute;padding:3px 8px;border-radius:5px;background:var(--popup-background);border:1px solid var(--popup-border);box-shadow:var(--shadow-popup);font-size:11px;white-space:nowrap}
.px-tip kbd{font:inherit;color:var(--text-secondary);margin-left:6px}
.px-panel-title{display:flex;align-items:center;gap:6px;height:32px;padding:0 8px 0 12px;font-weight:600;border-bottom:1px solid var(--separator)}
.px-panel-title .ad-spacer{flex:1}
.px-tint-bar{position:absolute;left:0;top:0;height:40px;width:760px;pointer-events:none}
.px-dlg-field{display:flex;flex-direction:column;gap:4px;text-align:left;width:100%}
"""

# ---------- small parts ----------

EXTRA_ICONS = {
    "gearshape": ["M8 10.2a2.2 2.2 0 1 0 0-4.4 2.2 2.2 0 0 0 0 4.4z",
                  "M8 1.8v1.6M8 12.6v1.6M14.2 8h-1.6M3.4 8H1.8M12.4 3.6l-1.1 1.1M4.7 11.3l-1.1 1.1M12.4 12.4l-1.1-1.1M4.7 4.7L3.6 3.6"],
    "plus.forwardslash.minus": ["M3 5h4M5 3v4", "M9 11h4", "M12 3L4 13"],
    "tray.full": ["M2 9l1.6-5.2A1 1 0 0 1 4.6 3h6.8a1 1 0 0 1 1 .8L14 9v3a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1V9z", "M2 9h3.5l1 1.5h3l1-1.5H14"],
    "list.bullet.rectangle": ["M2.5 2.5h11v11h-11z", "M5 6h6M5 8.5h6M5 11h4"],
    "clock": ["M8 14a6 6 0 1 0 0-12 6 6 0 0 0 0 12z", "M8 4.8V8l2.2 1.4"],
    "text.bubble": ["M3 3h10a1 1 0 0 1 1 1v6a1 1 0 0 1-1 1H7l-3 2.5V11H3a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z", "M5 6h6M5 8h4"],
    "doc.on.doc": ["M5.5 5.5h7v8h-7z", "M3.5 10.5v-8h7"],
    "trash": ["M3 4.5h10", "M6.5 4.5V3h3v1.5", "M4.5 4.5l.7 9h5.6l.7-9"],
    "pencil": ["M10.5 3l2.5 2.5L6 12.5H3.5V10z"],
    "star.fill": ["M8 2l1.8 3.7 4 .6-2.9 2.8.7 4L8 11.2 4.4 13.1l.7-4L2.2 6.3l4-.6z"],
    "tag": ["M2.5 2.5h5l6 6-5 5-6-6z", "M5.3 5.3h.01"],
    "square.stack": ["M4 4h8v8H4z", "M2 6.5V2.5h9"],
    "sparkle": ["M8 2v12M2 8h12M3.8 3.8l8.4 8.4M12.2 3.8l-8.4 8.4"],
    "bolt": ["M9 1.5L3.5 9H8l-1 5.5L12.5 7H8z"],
}


def ico(b, name, size=14, color=None):
    """An icon: the system's stand-in when it has the name, else a drawn one of the same SF Symbols name."""
    if name in EXTRA_ICONS:
        style = f' style="color:{color}"' if color else ""
        paths = "".join(f'<path d="{d}"/>' for d in EXTRA_ICONS[name])
        fill = ' fill="currentColor"' if name.endswith(".fill") else ' fill="none"'
        return (f'<svg class="px-ico" width="{size}" height="{size}" viewBox="0 0 16 16"{fill} stroke="currentColor" '
                f'stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"{style}>{paths}</svg>')
    out = b.xi("Icon", name=name, size=size)
    return f'<span style="display:flex;color:{color}">{out}</span>' if color else out


def sq(color, small=False):
    return f'<span class="px-sq{" is-small" if small else ""}" style="background: var(--px-{color})" aria-hidden="true"></span>'


def raw_row(title, detail=None, lead="", trail="", indent=0, selected=False, inactive=False, hover=False, title_style=""):
    cls = "ad-row" + (" is-selected" if selected else "") + (" is-inactive" if inactive else "") + (" is-hover" if hover else "")
    pad = f' style="padding-left: {8 + indent}px"' if indent else ""
    det = f'<span class="ad-row-detail ad-trunc">{detail}</span>' if detail else ""
    return (f'<div class="{cls}"{pad}><span class="ad-row-lead" style="align-items:center">{lead}</span>'
            f'<span class="ad-row-body"><span class="ad-row-line"><span class="ad-trunc" style="{title_style}">{title}</span></span>{det}</span>{trail}</div>')


def tree_row(b, name, depth=0, folder=False, open_=False, selected=False, dim=False, note="", color=None,
             bold=False, ring=False, hover=False, lead_extra=""):
    chev = ico(b, "chevron.down" if open_ else "chevron.right", 10) if folder else ""
    icon_color = color or ("var(--text-link)" if folder and not dim else "var(--text-muted)")
    icon = ico(b, "folder" if folder else "doc", 14, icon_color)
    cls = "ad-tree" + (" is-selected" if selected else "") + (" is-dim" if dim else "")
    style = f"padding-left: {8 + depth * 14}px"
    if ring:
        style += "; box-shadow: inset 0 0 0 2px var(--accent)"
    if hover:
        style += "; background: var(--row-hover)"
    weight = ("font-weight: 600; " if bold else "") + ("flex: none" if bold or lead_extra else "")
    return (f'<div class="{cls}" style="{style}"><span class="ad-tree-chevron">{chev}</span>{lead_extra}{icon}'
            f'<span class="ad-trunc" style="{weight}">{esc(name)}</span>{note}</div>')


def tree_note(text):
    return f'<span class="ad-tree-note ad-trunc">{text}</span>'


def branch_note(b, branch):
    return f'<span class="px-chip" style="min-width: 0; overflow: hidden">{ico(b, "arrow.triangle.branch", 11)}{esc(branch)}</span>'


def pop_item(b, label, lead="", end="", kbd="", chev=False, hover=False, muted=False):
    cls = "px-item" + (" is-hover" if hover else "")
    lab = f'<span class="ad-trunc{" px-muted" if muted else ""}">{label}</span>'
    return (f'<div class="{cls}">{lead}{lab}' + (f'<span class="px-end">{esc(end)}</span>' if end else "")
            + (f"<kbd>{kbd}</kbd>" if kbd else "") + (f'<span class="px-chev">{ico(b, "chevron.right", 10)}</span>' if chev else "") + "</div>")


def pop_title(b, text, open_=None):
    chev = ico(b, "chevron.down" if open_ else "chevron.right", 10) if open_ is not None else ""
    return f'<div class="px-title">{chev}{esc(text)}</div>'


def popup(inner, left, top, width):
    return f'<div class="px-pop" style="left: {left}px; top: {top}px; width: {width}px">{inner}</div>'


# ---------- fixtures shaped like the user's case ----------

SUITE = "lumen-suite"
SUITE_FOLDER = "~/work/tasks/lumen-suite"
REPOS = [
    # name, colour, branch or detached commit, where its repository lives
    dict(name="lumen-suite", color="c1", head="067e5f5", detached=True, repo="~/work/agency", changes=0),
    dict(name="lumen-app", color="c4", head="f30c-site-icons", repo="~/work/lumen/app", changes=3),
    dict(name="lumen-landing", color="c7", head="f30b-locale-urls", repo="~/work/lumen/landing", changes=1),
]
SUITE_TABS = [
    dict(agent="claude", title="Site icons", state="working", selected=True),
    dict(agent="codex", title="Locale URLs", state="waiting", unread=True),
    dict(agent="shell", title="npm run dev", state="running"),
    dict(agent="claude", title="Review MR 69", state="finished"),
]
SUITE_TALK = [
    [P.seg("> ", "t8"), "Add the site icons to the app's head and the manifest."],
    [],
    [P.seg("● ", "t2"), P.seg("Update", bold=True), "(lumen-app/resources/views/layouts/app.blade.php)"],
    [P.seg("  ⎿  Updated with 4 additions", "t8")],
    [],
    [P.seg("● ", "t2"), P.seg("Bash", bold=True), "(cd lumen-app && php artisan test --filter=Icons)"],
    [P.seg("  ⎿  ", "t8"), P.seg("PASS  Tests\\Feature\\SiteIconsTest (3 tests)", "t2")],
    [],
    [P.seg("✻ Checking the manifest… ", "t5"), P.seg("(1m 48s · esc to interrupt)", "t8")],
]


def suite_files(b, color_icons=False, nested_marks=True, ring_at=None, selected="SiteIcons.php"):
    """The Files tab of the proposal: the project's folder first, then its contents."""
    def c(kind):
        return f"var(--px-{kind})" if color_icons else None
    rows = [tree_row(b, SUITE, folder=True, open_=True, bold=True, note=tree_note(SUITE_FOLDER))]
    rows.append(tree_row(b, ".claude", 1, folder=True, dim=True))
    rows.append(tree_row(b, "docs", 1, folder=True))
    app_note = (f'<span class="ad-spacer"></span>{branch_note(b, "f30c-site-icons")}' if nested_marks else "")
    rows.append(tree_row(b, "lumen-app", 1, folder=True, open_=True, note=app_note, ring=ring_at == "lumen-app",
                         lead_extra=sq("c4", True) if nested_marks else ""))
    rows.append(tree_row(b, "app", 2, folder=True, open_=True, ring=ring_at == "app"))
    rows.append(tree_row(b, "Http", 3, folder=True))
    rows.append(tree_row(b, "SiteIcons.php", 3, selected=selected == "SiteIcons.php", color=c("php")))
    rows.append(tree_row(b, "resources", 2, folder=True))
    rows.append(tree_row(b, "vendor", 2, folder=True, dim=True))
    rows.append(tree_row(b, "composer.json", 2, color=c("json")))
    rows.append(tree_row(b, "vite.config.ts", 2, color=c("ts")))
    land_note = (f'<span class="ad-spacer"></span>{branch_note(b, "f30b-locale-urls")}' if nested_marks else "")
    rows.append(tree_row(b, "lumen-landing", 1, folder=True, note=land_note, lead_extra=sq("c7", True) if nested_marks else ""))
    rows.append(tree_row(b, "AGENTS.md", 1, color=c("md")))
    rows.append(tree_row(b, "CLAUDE.md", 1, color=c("md")))
    rows.append(tree_row(b, "README.md", 1, color=c("md")))
    rows.append(tree_row(b, "task.sh", 1, color=c("xml")))
    return ('<div style="padding: 0 10px 6px">' + b.xi("Field", search=True, placeholder="Find File", shortcut="⌘P") + "</div>"
            + "".join(rows))


def suite_side_panel(b, content, tab=0, environment="Shared folder", header=True, width="var(--side-panel-width)", control=True):
    head = ""
    if header:
        head = (f'<div style="padding: 4px 12px 8px; display: flex; flex-direction: column; gap: 2px">'
                f'<span><b style="font-weight: 600">{SUITE}</b> <span class="ad-muted">· {esc(environment)}</span></span></div>')
    seg = ""
    if control:
        seg = ('<div style="padding: 10px 10px 6px">'
               + b.xi("SegmentedControl", label="Side panel", options=["Files", "Changes", "Session", "Timeline"], value=tab) + "</div>")
    return f'<aside class="ad-island" aria-label="Side panel" style="width: {width}; flex: none">' + seg + head + content + "</aside>"


def other_projects(b, selected_suite=True):
    """Rows of the other projects, plain (the projects island's look)."""
    return (b.xi("SectionHeader", "Projects")
            + raw_row("harbor-api", "4 sessions · 1 running", lead=ico(b, "folder"))
            + raw_row("quill-cms", "3 sessions", lead=ico(b, "folder"))
            + raw_row("sandbox", "1 session", lead=ico(b, "folder")))


def projects_island(b, rows_html):
    return ('<div class="ad-column" style="width: var(--sidebar-width); flex: none">'
            '<div class="ad-island ad-projects" aria-label="Projects" style="flex: 1; min-height: 0; display: flex; flex-direction: column">'
            + b.xi("SearchButton") + f'<div class="ad-island-scroll">{rows_html}</div>'
            + '<div class="ad-island-footer">' + b.xi("ListRow", icon="folder.badge.plus", title="Add Project…") + "</div></div>"
            + P.slot(b, "AttentionIsland", style="flex: none; display: flex; flex-direction: column",
                     items=[{"title": "Locale URLs", "project": SUITE, "state": "waiting", "reason": "needs permission", "time": "14:21"}])
            + "</div>")


def suite_project_row(b, open_=True, detail="4 sessions · 2 running", selected=False, inactive=False):
    lead = f'<span class="ad-row-tree">{ico(b, "chevron.down" if open_ else "chevron.right", 10)}{ico(b, "pin.fill")}</span>'
    return raw_row(SUITE, detail, lead=lead, selected=selected, inactive=inactive)


def suite_window(b, sidebar_html, panel_html, top_props=None, overlay="", status=None, centre=None):
    props = dict(project=SUITE, folder=SUITE_FOLDER, branch="067e5f5 · detached")
    props.update(top_props or {})
    top = P.top_bar(b, **props)
    centre = centre or P.workspace(b, P.pane_header(b, "Claude Code · Site icons", folder=SUITE_FOLDER, state="working", state_text="working · 1m 48s"),
                                   P.terminal(b, SUITE_TALK), tab_list=SUITE_TABS, count=4)
    status = status or P.status_bar(b, left=f"Claude Code · {SUITE_FOLDER}", dot="working", state="working · 1m 48s", right="3 sessions running")
    return P.window(b, top, sidebar_html + centre + panel_html, status, overlay=overlay)


# ---------- boards ----------

BOARDS = []
NOTES = {}


def board(file, title, group, note, w=W, h=H):
    def wrap(fn):
        BOARDS.append(dict(file=file, title=title, group=group, w=w, h=h, fn=fn, note=note))
        return fn
    return wrap


def default_sidebar(b):
    rows = (b.xi("SectionHeader", "Pinned") + suite_project_row(b, open_=False, selected=True) + other_projects(b))
    return projects_island(b, rows)


# P1 — Files tab

@board("Proposal-Files-Menu.dc.html", "P1.1 Files · the project's folder first · right-click menu", "files",
       "P1.1 Files tab\n\n• The tree starts with the project's folder (bold name, its path muted), as in PhpStorm; everything else is one level deeper. The header keeps the environment only (\"Shared folder\", \"Worktree · …\").\n"
       "• Right click on a folder or a file:\n  New ▸ File… / Folder… — in the clicked folder (for a file, in its folder).\n  Open (files), Insert @Path / Insert Path in the shown terminal (as now).\n  Copy Path/Reference… ⇧⌘C (P1.2), Show in Finder.\n  Rename… and Delete… (P1.3).\n"
       "• The clicked row gets the focus ring of macOS until the menu closes.\n• Nothing here touches Git: a new or renamed file is just a file; Changes shows it as Git sees it.")
def _files_menu(b):
    menu = b.xi("Menu", style={"minWidth": 250}, sections=[
        {"items": [{"label": "New", "submenu": True, "hover": True}]},
        {"items": [{"label": "Insert @Path in “Site icons”"}, {"label": "Insert Path in “Site icons”"}]},
        {"items": [{"label": "Copy Path/Reference…", "shortcut": "⇧⌘C"}, {"label": "Show in Finder"}]},
        {"items": [{"label": "Rename…"}, {"label": "Delete…", "shortcut": "⌘⌫"}]}])
    sub = b.xi("Menu", style={"minWidth": 170}, sections=[{"items": [{"label": "File…"}, {"label": "Folder…"}]}])
    overlay = (f'<div style="position: absolute; left: 928px; top: 256px">{menu}</div>'
               f'<div style="position: absolute; left: 756px; top: 256px">{sub}</div>')
    panel = suite_side_panel(b, suite_files(b, nested_marks=False, ring_at="app"))
    return suite_window(b, default_sidebar(b), panel, overlay=overlay)


@board("Proposal-Copy-Path.dc.html", "P1.2 Copy Path/Reference…", "files",
       "P1.2 Copy Path/Reference… (⇧⌘C copies the absolute path at once)\n\n"
       "A small popup at the row: each line is what is copied, with its value; ↑ / ↓ and Return, or a click; Escape closes.\n"
       "• Absolute Path — /Users/you/work/tasks/lumen-suite/lumen-app/app\n• File Name — app\n• Path from Project Root — from the project's folder: lumen-app/app\n"
       "• Path from Repository Root — from the root of the repository that holds it: app (lumen-app is a repository of its own)\n"
       "• @Path for an agent — @lumen-app/app/, the form Claude Code and Codex read\n\nThe lines whose value would repeat another one are still shown (the same order every time).")
def _copy_path(b):
    rows = [("Absolute Path", "⇧⌘C", "/Users/you/work/tasks/lumen-suite/lumen-app/app", True),
            ("File Name", "", "app", False), ("Path from Project Root", "", "lumen-app/app", False),
            ("Path from Repository Root", "", "app", False), ("@Path for an Agent", "", "@lumen-app/app/", False)]
    inner = ('<div style="text-align:center;font-weight:600;padding:2px 0 6px">Copy</div>'
             + "".join(f'<div class="px-item{" is-hover" if hov else ""}" style="display:grid;grid-template-columns:170px 40px 1fr;gap:8px">'
                       f'<span>{esc(lab)}</span><span class="px-muted ad-secondary">{k}</span>'
                       f'<span class="ad-trunc ad-secondary px-muted">{esc(v)}</span></div>' for lab, k, v, hov in rows))
    overlay = popup(inner, 690, 230, 520)
    panel = suite_side_panel(b, suite_files(b, nested_marks=False, ring_at="app"))
    return suite_window(b, default_sidebar(b), panel, overlay=overlay)


@board("Proposal-File-Dialogs.dc.html", "P1.3 New File… · Rename… · Delete…", "files",
       "P1.3 The three dialogs (sheets on the window)\n\n"
       "• New File… / New Folder…: one field; a / makes the folders on the way (Rules/Discount.php). An existing name is refused under the field. A new file opens in the editor.\n"
       "• Rename…: the name selected without its extension; an open file's tab follows the new name; an editor with unsaved text is saved first.\n"
       "• Delete…: moves to the Trash (Finder's Put Back returns it), never removes for good. A folder says how many items it holds. A file open with a draft says so; its tab closes.\n\n"
       "Agents in the same folder see the change at once, as with any program.")
def _file_dialogs(b):
    def sheet(title, field_label, value, hint, buttons, error=None):
        return ('<div class="ad-sheet" role="dialog" style="width: 360px">'
                f'<div style="font-weight: 600">{esc(title)}</div>'
                + b.xi("Field", label=field_label, value=value, focused=True, hint=hint, error=error)
                + '<div class="ad-hrow ad-native" style="justify-content: flex-end; gap: 8px">'
                + "".join(b.xi("Button", lab, prominent=prom or None) for lab, prom in buttons) + "</div></div>")
    new = sheet("New File in lumen-app/app/Http", "Name", "Rules/Discount.php", "A / makes the folders on the way.",
                [("Cancel", False), ("Create", True)])
    ren = sheet("Rename “SiteIcons.php”", "New name", "SiteIconList.php", "The open tab follows the new name.",
                [("Cancel", False), ("Rename", True)])
    dele = b.xi("Dialog", title="Move “Http” to the Trash?", icon="folder",
                message="The folder and its 12 items go to the Trash; Put Back in Finder returns them. SiteIcons.php is open in the editor: its tab closes.",
                buttons=["Cancel", {"label": "Move to Trash", "prominent": True}])
    overlay = (f'<div style="position: absolute; left: 270px; top: 60px">{new}</div>'
               f'<div style="position: absolute; left: 660px; top: 60px">{ren}</div>'
               f'<div style="position: absolute; left: 470px; top: 340px">{dele}</div>')
    panel = suite_side_panel(b, suite_files(b, nested_marks=False))
    return suite_window(b, default_sidebar(b), panel, overlay=overlay)


# P2 — several repositories in one project

REPOS_NOTE_COMMON = ("\n\nThe case: the project's folder is a linked worktree of ~/work/agency (detached at 067e5f5) and holds two more repositories, "
                     "lumen-app and lumen-landing, each a worktree on its own branch. Today the project's row opens the worktrees of ~/work/agency only "
                     "(main, the project's folder itself, another task's folder) and says nothing of lumen-app and lumen-landing.")


@board("Proposal-Repos-A.dc.html", "P2.A Repositories under the project (recommended)", "repos",
       "P2.A Repositories under the project — recommended\n\n"
       "• The project's row opens to the repositories found in its folder (the folder itself and its first two levels), each with its colour square, name and branch (or the short commit when detached) and its changes count.\n"
       "• A repository row shows its Changes and is where Branches (P3) and New Session Here start; the sessions stay the project's.\n"
       "• Worktrees of those repositories that live elsewhere are a folded line at the end (\"Other worktrees · 2\"): they open as now (another environment).\n"
       "• The Files tree marks a nested repository with its square and branch." + REPOS_NOTE_COMMON)
def _repos_a(b):
    rows = [b.xi("SectionHeader", "Pinned"), suite_project_row(b, selected=True, inactive=True)]
    for i, r in enumerate(REPOS):
        head = (r["head"] + " · detached") if r.get("detached") else r["head"]
        det = head + (f" · {r['changes']} changed" if r["changes"] else "")
        rows.append(raw_row(r["name"], det, lead=f'<span class="ad-row-tree is-child">{sq(r["color"])}</span>', selected=i == 1))
    rows.append(raw_row('<span class="px-muted">Other worktrees</span>', None,
                        lead=f'<span class="ad-row-tree is-child">{ico(b, "chevron.right", 10)}</span>',
                        trail='<span class="ad-row-end" style="margin-left:0">2</span>'))
    sidebar = projects_island(b, "".join(rows) + other_projects(b))
    panel = suite_side_panel(b, suite_files(b))
    return suite_window(b, sidebar, panel)


@board("Proposal-Repos-B.dc.html", "P2.B Environments explained · repositories in Changes", "repos",
       "P2.B Keep the worktree tree, say what each row is\n\n"
       "• The tree stays a list of environments (where a session starts), but each row says its folder: \"This folder\" first, then \"Other worktrees of agency\" with their paths.\n"
       "• The repositories inside the folder appear in the Changes tab: one section per repository with its square, branch and changes; a click on the branch opens Branches (P3).\n"
       "• The smallest change; the sidebar still does not show lumen-app and lumen-landing at a glance." + REPOS_NOTE_COMMON)
def _repos_b(b):
    rows = [b.xi("SectionHeader", "Pinned"), suite_project_row(b, selected=True, inactive=True),
            raw_row("This folder", "067e5f5 · detached · 4 sessions", lead=f'<span class="ad-row-tree is-child">{ico(b, "folder")}</span>', selected=True),
            '<div class="ad-row-detail" style="padding: 6px 12px 2px 46px">Other worktrees of agency</div>',
            raw_row("main", "~/work/agency", lead=f'<span class="ad-row-tree is-child">{ico(b, "arrow.triangle.branch")}</span>'),
            raw_row("harbor-task", "~/work/tasks/harbor-task", lead=f'<span class="ad-row-tree is-child">{ico(b, "arrow.triangle.branch")}</span>')]
    sidebar = projects_island(b, "".join(rows) + other_projects(b))
    sections = ""
    for r in REPOS:
        head = (r["head"] + " · detached") if r.get("detached") else r["head"]
        sections += (f'<div class="ad-section" style="gap:6px">{sq(r["color"])}<span style="color:var(--text-primary); white-space: nowrap">{r["name"]}</span>'
                     f'<span class="ad-spacer"></span><span class="px-chip" style="font-weight:400">{ico(b, "arrow.triangle.branch", 11)}{esc(head)}{ico(b, "chevron.down", 9)}</span></div>')
        if r["name"] == "lumen-app":
            sections += (b.xi("ChangeRow", kind="modified", name="app.blade.php", folder="resources/views/layouts", selected=True)
                         + b.xi("ChangeRow", kind="added", name="SiteIcons.php", folder="app/Http")
                         + b.xi("ChangeRow", kind="untracked", name="site.webmanifest", folder="public"))
        elif r["name"] == "lumen-landing":
            sections += b.xi("ChangeRow", kind="modified", name="routes.php", folder="config")
        else:
            sections += '<div class="ad-row-detail" style="padding: 2px 14px 6px">No changes</div>'
    panel = suite_side_panel(b, sections, tab=1)
    return suite_window(b, sidebar, panel)


@board("Proposal-Repos-C.dc.html", "P2.C Repositories and their worktrees", "repos",
       "P2.C Two levels: repositories, then each one's worktrees\n\n"
       "• The project's row opens to its repositories (as A); a repository opens to its own worktrees elsewhere (lumen-app: f18c-grok-search, soon-models), each an environment to switch to.\n"
       "• The fullest picture, also the longest list: a project with three repositories and five worktrees is nine rows. Folded by default." + REPOS_NOTE_COMMON)
def _repos_c(b):
    rows = [b.xi("SectionHeader", "Pinned"), suite_project_row(b, selected=True, inactive=True)]
    for r in REPOS:
        head = (r["head"] + " · detached") if r.get("detached") else r["head"]
        open_ = r["name"] == "lumen-app"
        lead = f'<span class="ad-row-tree is-child">{ico(b, "chevron.down" if open_ else "chevron.right", 10)}{sq(r["color"])}</span>'
        rows.append(raw_row(r["name"], head, lead=lead, selected=open_))
        if open_:
            for wt, folder in [("f18c-grok-search", "~/work/tasks/f18c"), ("soon-models", "~/work/tasks/soon")]:
                rows.append(raw_row(wt, folder, lead=ico(b, "arrow.triangle.branch"), indent=46))
    sidebar = projects_island(b, "".join(rows) + other_projects(b))
    panel = suite_side_panel(b, suite_files(b))
    return suite_window(b, sidebar, panel)


# P3 — switching a branch

BRANCH_NOTE_COMMON = ("\n\nIn every variant: Checkout runs git switch in that repository's folder (a remote branch: a local one tracking it), never forced; "
                      "Git's own refusal (\"your local changes would be overwritten\") is shown as it is. When sessions are running in that folder AIDesk asks first "
                      "(\"2 agents are working in lumen-app: they will see the other branch's files\"). No commit, push, pull or merge from the UI "
                      "(PRODUCT.md, 2026-10-20): switching a branch is a change of that decision, recorded when you choose.")


def branch_menu_main(b, hover_repo="lumen-app"):
    inner = ('<div class="px-pop-head">' + b.xi("Field", search=True, placeholder="Search for branches and repositories", focused=True) + "</div>"
             + pop_item(b, "New Branch…", lead=ico(b, "plus", 13), kbd="⌥⌘N") + pop_item(b, "Checkout Tag or Revision…", lead=ico(b, "tag", 13))
             + '<div class="px-sep"></div>')
    for r in REPOS:
        inner += pop_item(b, r["name"], lead=sq(r["color"]), end=r["head"], chev=True, hover=r["name"] == hover_repo)
    inner += ('<div class="px-sep"></div>' + pop_title(b, "Recent Branches in lumen-suite", True)
              + pop_item(b, "main", lead=ico(b, "star.fill", 12, "var(--status-warning)"), end="origin/main", chev=True)
              + pop_title(b, "Local Branches in lumen-suite", False) + pop_title(b, "Remote Branches in lumen-suite", False))
    return inner


def branch_menu_repo(b):
    inner = (pop_item(b, "New Branch…", lead=ico(b, "plus", 13), kbd="⌥⌘N") + pop_item(b, "Checkout Tag or Revision…", lead=ico(b, "tag", 13))
             + '<div class="px-sep"></div>' + pop_title(b, "Recent Branches in lumen-app", True))
    for name, remote, cur, hov in [("f30c-site-icons", "origin/f30c-site-icons", True, False), ("f30a-icons-meta", "origin/f30a-icons-meta", False, True),
                                   ("f28b-lead-delete", "origin/f28b-lead-delete", False, False), ("alert-console-redact", "origin/alert-console-redact", False, False)]:
        lead = ico(b, "star.fill", 12, "var(--status-warning)") if cur else ico(b, "arrow.triangle.branch", 12)
        inner += pop_item(b, name, lead=lead, end=remote, chev=True, hover=hov)
    inner += pop_title(b, "Local Branches in lumen-app", False) + pop_title(b, "Remote Branches in lumen-app", False)
    return inner


def branch_menu_actions(b):
    return (pop_item(b, "Checkout", hover=True) + pop_item(b, "New Branch from “f30a-icons-meta”…")
            + '<div class="px-sep"></div>' + pop_item(b, "Copy Branch Name"))


@board("Proposal-Branch-A.dc.html", "P3.A Branch popup from the top bar (recommended)", "branch",
       "P3.A Branches from the top bar — recommended (as PhpStorm)\n\n"
       "• The branch in the top bar becomes a button (⌥⌘B or a click). The popup: search; New Branch…; Checkout Tag or Revision…; every repository of the project with its square and branch; the current repository's recent, local and remote branches.\n"
       "• A repository opens its own list; a branch opens Checkout / New Branch from it… / Copy Branch Name.\n"
       "• Typing filters branches of every repository at once (\"icons\" finds f30c-site-icons and f30a-icons-meta in lumen-app)." + BRANCH_NOTE_COMMON)
def _branch_a(b):
    overlay = (popup(branch_menu_main(b), 256, 44, 420) + popup(branch_menu_repo(b), 680, 196, 440)
               + popup(branch_menu_actions(b), 1124, 280, 240))
    sidebar = projects_island(b, b.xi("SectionHeader", "Pinned") + suite_project_row(b, open_=False, selected=True) + other_projects(b))
    return suite_window(b, sidebar, suite_side_panel(b, suite_files(b)), top_props=dict(branch="067e5f5 · detached ▾"), overlay=overlay)


@board("Proposal-Branch-B.dc.html", "P3.B Branches of each repository in the status bar", "branch",
       "P3.B The status bar shows every repository's branch; a click opens a quick switch\n\n"
       "• The status bar's left part: a square and a branch per repository (lumen-suite 067e5f5 · lumen-app f30c-site-icons · lumen-landing f30b-locale-urls).\n"
       "• A click opens a centred list for that repository (as ⌘K): type to filter, Return checks out; Create Branch… and Create Branch From… on top; local and remote branches with their last commit time.\n"
       "• Keyboard first and always visible; one repository at a time." + BRANCH_NOTE_COMMON)
def _branch_b(b):
    items = ""
    for r in REPOS:
        on = r["name"] == "lumen-app"
        items += (f'<span class="px-branch{" is-on" if on else ""}" style="height:20px;font-size:11px">{sq(r["color"], True)}'
                  f'{ico(b, "arrow.triangle.branch", 11)}{esc(r["head"])}</span>')
    status = (f'<footer class="ad-statusbar" style="gap:4px">{items}<span class="ad-spacer"></span>'
              f'<span class="ad-statusbar-right">3 sessions running</span></footer>')
    rows = ""
    for name, when, hov in [("f30c-site-icons", "current", False), ("f30a-icons-meta", "2 hours ago", True), ("f28b-lead-delete", "yesterday", False),
                            ("alert-console-redact", "3 days ago", False), ("production", "4 days ago", False)]:
        rows += pop_item(b, name, lead=ico(b, "checkmark" if when == "current" else "arrow.triangle.branch", 12), end=when, hover=hov)
    remote = "".join(pop_item(b, n, lead=ico(b, "arrow.triangle.branch", 12), end=w, muted=True)
                     for n, w in [("origin/f31a-pricing-page", "today"), ("origin/f29d-lead-export", "last week")])
    inner = ('<div class="px-pop-head">' + b.xi("Field", search=True, value="Switch branch in lumen-app", focused=True) + "</div>"
             + pop_item(b, "Create Branch…", lead=ico(b, "plus", 13)) + pop_item(b, "Create Branch From…", lead=ico(b, "plus", 13))
             + '<div class="px-sep"></div>' + pop_title(b, "Local") + rows + pop_title(b, "Remote · origin") + remote)
    overlay = popup(inner, 470, 110, 500)
    sidebar = projects_island(b, b.xi("SectionHeader", "Pinned") + suite_project_row(b, open_=False, selected=True) + other_projects(b))
    return suite_window(b, sidebar, suite_side_panel(b, suite_files(b)), overlay=overlay, status=status)


@board("Proposal-Branch-C.dc.html", "P3.C A Branches tab in the side panel", "branch",
       "P3.C A fifth tab of the side panel: Branches\n\n"
       "• A repository picker (its square and name), a search, then Local (★ the current one) and Remote · origin as a tree, each with its last commit time.\n"
       "• Double click or Return: Checkout, with the confirmation when sessions run there (shown). The right-click menu: Checkout, New Branch from it…, Copy Branch Name.\n"
       "• Always in view while open; costs the side panel's room and a fifth tab." + BRANCH_NOTE_COMMON)
def _branch_c(b):
    picker = (f'<div style="padding: 4px 10px 6px; display:flex; gap:6px; align-items:center">'
              f'<span class="ad-native"><span class="ad-button is-small" style="display:inline-flex;gap:6px;align-items:center">{sq("c4")}lumen-app{ico(b, "chevron.down", 9)}</span></span>'
              f'<span class="ad-spacer"></span>{b.xi("IconButton", icon="plus", label="New Branch…", small=True)}</div>'
              '<div style="padding: 0 10px 6px">' + b.xi("Field", search=True, placeholder="Filter branches") + "</div>")
    local = [("f30c-site-icons", "now", True, False), ("f30a-icons-meta", "2 h", False, True), ("f28b-lead-delete", "1 d", False, False),
             ("alert-console-redact", "3 d", False, False), ("production", "4 d", False, False)]
    rows = tree_row(b, "Local", folder=True, open_=True, bold=True)
    for n, t, cur, sel in local:
        lead = ico(b, "star.fill", 12, "var(--status-warning)") if cur else ico(b, "arrow.triangle.branch", 12, "var(--text-muted)")
        rows += (f'<div class="ad-tree{" is-selected" if sel else ""}" style="padding-left: 36px">{lead}<span class="ad-trunc">{n}</span>'
                 f'<span class="ad-spacer"></span><span class="ad-tree-note">{t}</span></div>')
    rows += tree_row(b, "Remote · origin", folder=True, open_=False, bold=True)
    content = picker + rows
    aside = ('<aside class="ad-island" aria-label="Side panel" style="width: var(--side-panel-width); flex: none">'
             '<div style="padding: 10px 10px 6px">'
             + b.xi("SegmentedControl", label="Side panel", options=["Files", "Changes", "Branches", "Session", "Timeline"], value=2)
             + "</div>" + content + "</aside>")
    dialog = b.xi("Dialog", title="Check out “f30a-icons-meta” in lumen-app?", icon="arrow.triangle.branch",
                  message="Claude Code “Site icons” is working in this folder: it will see the files of the other branch. Git keeps your uncommitted changes or refuses.",
                  buttons=["Cancel", {"label": "Checkout", "prominent": True}])
    overlay = f'<div style="position: absolute; left: 480px; top: 250px">{dialog}</div>'
    sidebar = projects_island(b, b.xi("SectionHeader", "Pinned") + suite_project_row(b, open_=False, selected=True) + other_projects(b))
    return suite_window(b, sidebar, aside, overlay=overlay)


# P4 — more colour

COLOR_NOTE_COMMON = ("\n\nAll variants keep the text colours and their contrast (≥ 4.5:1); the new colours mark, they never carry words alone. "
                     "Eight project colours, light and dark (tokens project-color-1…8), picked automatically and changed from the project's menu.")


def color_sidebar(b, tint=False, tinted_selection=False):
    projects = [("lumen-suite", "c1", "4 sessions · 2 running", True), ("harbor-api", "c6", "4 sessions · 1 running", False),
                ("quill-cms", "c4", "3 sessions", False), ("orbit-docs", "c7", "2 sessions · 1 finished", False), ("sandbox", "c3", "1 session", False)]
    rows = b.xi("SectionHeader", "Pinned")
    for i, (n, c, d, sel) in enumerate(projects):
        if i == 2:
            rows += b.xi("SectionHeader", "Projects")
        lead = ico(b, "folder", 14, f"var(--px-{c})")
        style = ""
        cls_sel = sel
        row = raw_row(n, d, lead=lead, selected=cls_sel)
        if sel and tinted_selection:
            row = row.replace('class="ad-row is-selected"', f'class="ad-row" style="background: color-mix(in srgb, var(--px-{c}) 18%, transparent)"', 1)
        rows += row
    return projects_island(b, rows)


def color_tabs(b, stripe=False, tinted=False):
    out = ""
    for t in SUITE_TABS:
        agent = t["agent"]
        mark = {"claude": "✳", "codex": "›", "shell": "$"}[agent]
        cls = "ad-tab" + (" is-selected" if t.get("selected") else "")
        style = ""
        if t.get("selected") and stripe:
            style = "box-shadow: inset 0 2px 0 var(--px-c1)"
        if tinted and not t.get("selected"):
            style = f"background: color-mix(in srgb, var(--px-{agent}) 10%, transparent)"
        out += (f'<div class="{cls}" style="{style}">' + b.xi("StatusDot", state=t["state"], unread=t.get("unread"))
                + f'<span class="ad-tab-mark" style="color: var(--px-{agent}); font-weight:600">{mark}</span>'
                f'<span class="ad-tab-title">{esc(t["title"])}</span></div>')
    return ('<div class="ad-tabrow" role="tablist" aria-label="Sessions">'
            + b.xi("IconButton", icon="chevron.left", label="Earlier tabs", small=True, disabled=True)
            + f'<div class="ad-tabs">{out}</div><div class="ad-tabrow-end">'
            + b.xi("IconButton", icon="list.bullet", label="All sessions (⌘E)", text="All 4") + b.xi("IconButton", icon="plus", label="New session (⌘T)")
            + "</div></div>")


def color_window(b, stripe=False, tint=False, tinted_tabs=False, tinted_selection=False, tinted_status=False):
    centre = ('<section class="ad-island" aria-label="Workspace" style="flex: 1">' + color_tabs(b, stripe, tinted_tabs)
              + P.pane_header(b, "Claude Code · Site icons", folder=SUITE_FOLDER, state="working", state_text="working · 1m 48s")
              + P.terminal(b, SUITE_TALK) + "</section>")
    status = None
    if tinted_status:
        status = (f'<footer class="ad-statusbar" style="background: color-mix(in srgb, var(--px-c1) 14%, transparent)">'
                  f'<span class="ad-trunc">Claude Code · {SUITE_FOLDER}</span><span class="ad-spacer"></span>'
                  f'<span class="ad-statusbar-right">3 sessions running</span></footer>')
    overlay = ""
    if tint:
        overlay = ('<div class="px-tint-bar" style="background: linear-gradient(90deg, color-mix(in srgb, var(--px-c1) 38%, transparent) 0%, color-mix(in srgb, var(--px-c1) 16%, transparent) 55%, transparent); '
                   'border-radius: var(--island-radius) 0 0 0"></div>')
    panel = suite_side_panel(b, suite_files(b, color_icons=True))
    return suite_window(b, color_sidebar(b, tint, tinted_selection), panel, centre=centre, overlay=overlay, status=status)


@board("Proposal-Color-A.dc.html", "P4.A Colour in the marks", "color",
       "P4.A Colour only in the marks — the calmest\n\n• File symbols by type (PHP violet, TS and Markdown blue, JSON orange, scripts teal); folders stay blue.\n"
       "• Each project's folder symbol in its project colour; the repositories' squares (P2) use the same colours.\n• The agents' marks in the tabs: Claude Code ✳ orange, Codex › teal, Shell $ green.\n• Surfaces, selection and the accent stay as they are." + COLOR_NOTE_COMMON)
def _color_a(b):
    return color_window(b)


@board("Proposal-Color-B.dc.html", "P4.B Project colour in the frame (recommended)", "color",
       "P4.B A + the project's colour in the frame — recommended\n\n• The top bar's left part takes a soft gradient of the shown project's colour (as PhpStorm's project colour), so the window says which project it is at a glance.\n"
       "• The selected session tab has a 2 pt line of the project's colour on top.\n• Everything else as A." + COLOR_NOTE_COMMON)
def _color_b(b):
    return color_window(b, stripe=True, tint=True)


@board("Proposal-Color-C.dc.html", "P4.C Colourful", "color",
       "P4.C B + tinted surfaces — the loudest\n\n• The project's row selection, the status bar and the tabs take light tints (the project's colour, each agent's colour for its tabs).\n"
       "• More colour on screen all the time; the attention colours (waiting orange, failed red) compete with it more." + COLOR_NOTE_COMMON)
def _color_c(b):
    return color_window(b, stripe=True, tint=True, tinted_tabs=True, tinted_selection=True, tinted_status=True)


# P5 — monochrome tool icons

RAIL_RIGHT = [("folder", "Files", "⌘1"), ("plus.forwardslash.minus", "Changes", "⌘2"), ("arrow.triangle.branch", "Branches", "⌘3"),
              ("text.bubble", "Session", "⌘4"), ("clock", "Timeline", "⌘5")]
ICONS_NOTE_COMMON = ("\n\nMonochrome SF Symbols in text-muted, the shown one in the accent on the selection colour; a tooltip names it with its shortcut. "
                     "A dot marks something new behind an icon (the Attention one: a session waits).")


def rail(b, items, on=None, hover=None, bottom=(), island=True, dot=None):
    out = ""
    for name, label, _ in items:
        cls = "px-rail-btn" + (" is-on" if label == on else "") + (" is-hover" if label == hover else "")
        d = '<span class="px-rail-dot"></span>' if label == dot else ""
        out += f'<div class="{cls}" title="{label}">{ico(b, name, 16)}{d}</div>'
    if bottom:
        out += '<span class="ad-spacer" style="flex:1"></span>'
        for name, label, _ in bottom:
            cls = "px-rail-btn" + (" is-on" if label == on else "") + (" is-hover" if label == hover else "")
            d = '<span class="px-rail-dot"></span>' if label == dot else ""
            out += f'<div class="{cls}" title="{label}">{ico(b, name, 16)}{d}</div>'
    return f'<div class="px-rail{" is-island" if island else ""}">{out}</div>'


def panel_with_title(b, title, content, actions=""):
    return ('<aside class="ad-island" aria-label="Side panel" style="width: var(--side-panel-width); flex: none">'
            f'<div class="px-panel-title">{esc(title)}<span class="ad-spacer"></span>{actions}</div>'
            + '<div style="height:6px"></div>' + content + "</aside>")


@board("Proposal-Icons-A.dc.html", "P5.A A tool strip on the right (recommended)", "icons",
       "P5.A A strip of tool icons at the right edge — recommended\n\n• The side panel's tabs become icons in a narrow strip (Files, Changes, Branches, Session, Timeline; Settings at the bottom), as PhpStorm's tool window bar.\n"
       "• A click shows that panel; a click on the shown one hides the panel (as ⌘B). The panel gets a title line in place of the segmented control.\n"
       "• Room for more tools later without a crowded segmented control." + ICONS_NOTE_COMMON)
def _icons_a(b):
    strip = rail(b, RAIL_RIGHT, on="Files", hover="Branches", bottom=[("gearshape", "Settings", "⌘,")])
    panel = panel_with_title(b, "Files", suite_files(b), b.xi("IconButton", icon="ellipsis", label="Files options", small=True))
    tip = '<div class="px-tip" style="left: 1306px; top: 118px">Branches<kbd>⌘3</kbd></div>'
    sidebar = default_sidebar(b)
    return suite_window(b, sidebar, panel + strip, overlay=tip, top_props=dict(sidePanel=True))


@board("Proposal-Icons-B.dc.html", "P5.B Strips on both sides", "icons",
       "P5.B Strips on both sides\n\n• Left strip: Projects, Attention (a dot while a session waits), Search ⌘K; right strip: the side panel's tools as A.\n"
       "• The left column can fold to the strip alone and still show who waits.\n• The most IDE-like; two more vertical lines on screen." + ICONS_NOTE_COMMON)
def _icons_b(b):
    left = rail(b, [("folder", "Projects", ""), ("bell", "Attention", ""), ("magnifyingglass", "Search", "⌘K")], on="Projects", dot="Attention",
                bottom=[("gearshape", "Settings", "⌘,")])
    right = rail(b, RAIL_RIGHT, on="Changes", bottom=[("info.circle", "Diagnostics", "")])
    rows = b.xi("SectionHeader", "Pinned") + suite_project_row(b, open_=False, selected=True) + other_projects(b)
    island = ('<div class="ad-column" style="width: var(--sidebar-width); flex: none">'
              '<div class="ad-island ad-projects" aria-label="Projects" style="flex: 1; min-height: 0; display: flex; flex-direction: column">'
              f'<div class="px-panel-title">Projects<span class="ad-spacer"></span>{b.xi("IconButton", icon="plus", label="Add Project…", small=True)}</div>'
              f'<div class="ad-island-scroll">{rows}</div></div>'
              + P.slot(b, "AttentionIsland", style="flex: none; display: flex; flex-direction: column",
                       items=[{"title": "Locale URLs", "project": SUITE, "state": "waiting", "reason": "needs permission", "time": "14:21"}]) + "</div>")
    changes = ""
    for r in REPOS[1:]:
        changes += (f'<div class="ad-section" style="gap:6px">{sq(r["color"])}<span style="color:var(--text-primary); white-space: nowrap">{r["name"]}</span>'
                    f'<span class="ad-spacer"></span><span class="px-chip" style="font-weight:400">{ico(b, "arrow.triangle.branch", 11)}{r["head"]}</span></div>')
        changes += (b.xi("ChangeRow", kind="modified", name="app.blade.php", folder="resources/views/layouts", selected=True)
                    + b.xi("ChangeRow", kind="added", name="SiteIcons.php", folder="app/Http")) if r["name"] == "lumen-app" else b.xi("ChangeRow", kind="modified", name="routes.php", folder="config")
    panel = panel_with_title(b, "Changes", changes, b.xi("IconButton", icon="arrow.clockwise", label="Refresh", small=True))
    return suite_window(b, left + island, panel + right)


@board("Proposal-Icons-C.dc.html", "P5.C Icons in the top bar and the tabs", "icons",
       "P5.C Keep the layout, add icons where words are now\n\n• The segmented control shows icons with short labels; the top bar gets icon buttons on the right (Search ⌘K, Branches, Attention with its dot, Settings).\n"
       "• The pane header's actions are icons (Stop, Resume, Split, More).\n• The least change of layout; fewer new places to look." + ICONS_NOTE_COMMON)
def _icons_c(b):
    seg = '<div class="ad-segmented ad-native" role="tablist" aria-label="Side panel">'
    for i, (name, label, _) in enumerate(RAIL_RIGHT):
        seg += (f'<button type="button" class="{"is-on" if i == 0 else ""}" style="display:inline-flex;align-items:center;justify-content:center;gap:4px" title="{label}">'
                f'{ico(b, name, 13)}</button>')
    seg += "</div>"
    panel = ('<aside class="ad-island" aria-label="Side panel" style="width: var(--side-panel-width); flex: none">'
             f'<div style="padding: 10px 10px 6px">{seg}</div>'
             f'<div style="padding: 4px 12px 8px"><b style="font-weight: 600">Files</b> <span class="ad-muted">· Shared folder</span></div>'
             + suite_files(b) + "</aside>")
    icons = "".join(f'<div class="px-rail-btn" title="{t}" style="width:26px;height:26px">{ico(b, n, 15)}{d}</div>'
                    for n, t, d in [("magnifyingglass", "Search ⌘K", ""), ("arrow.triangle.branch", "Branches", ""),
                                    ("bell", "Attention", '<span class="px-rail-dot"></span>'), ("gearshape", "Settings", "")])
    overlay = f'<div style="position: absolute; right: 150px; top: 7px; display: flex; gap: 2px">{icons}</div>'
    return suite_window(b, default_sidebar(b), panel, overlay=overlay)


GROUPS = [
    ("files", "P1 · Files tab: the project's folder first, New, Copy Path/Reference…, Rename…, Delete…"),
    ("repos", "P2 · Several repositories in one project — choose A, B or C"),
    ("branch", "P3 · Switching a branch — choose A, B or C"),
    ("color", "P4 · More colour — choose A, B, C or none"),
    ("icons", "P5 · Monochrome tool icons — choose A, B, C or none"),
]


def main():
    canvas_path = ROOT / "canvas.json"
    canvas = json.loads(canvas_path.read_text(encoding="utf-8"))
    for name in [k for k, v in canvas["boards"].items() if v.get("page") == PAGE]:
        del canvas["boards"][name]
    canvas["order"] = [n for n in canvas["order"] if n in canvas["boards"]]
    canvas["notes"] = {k: v for k, v in canvas["notes"].items() if v.get("page") != PAGE}
    canvas["pages"] = [p for p in canvas["pages"] if p["id"] != PAGE] + [{"id": PAGE, "name": "Proposals · phase 11"}]
    y = 0
    for group, label in GROUPS:
        members = [bd for bd in BOARDS if bd["group"] == group]
        canvas["notes"][f"p-group-{group}"] = {"x": 0, "y": y - 260, "text": label, "kind": "title1",
                                               "maxW": sum(m["w"] + 80 for m in members) - 80, "page": PAGE}
        x = 0
        for bd in members:
            b = P.Board()
            markup = bd["fn"](b)
            markup = markup.replace("<x-dc>", "<x-dc>", 1)
            vals = {k: v for k, v in b.vals.items() if v is not None}
            html_text = P.page(bd["title"], markup, vals, bd["w"], bd["h"])
            html_text = html_text.replace("a:hover{color:var(--text-link)}</style>", "a:hover{color:var(--text-link)}" + CSS.replace("\n", "") + "</style>", 1)
            (ROOT / bd["file"]).write_text(html_text, encoding="utf-8")
            canvas["boards"][bd["file"]] = {"x": x, "y": y, "w": bd["w"], "h": bd["h"], "title": bd["title"], "page": PAGE}
            canvas["order"].append(bd["file"])
            canvas["notes"][f"p-note-{bd['file'][:-8]}"] = {"x": x, "y": y + bd["h"] + 40, "w": 900, "maxH": 640, "text": bd["note"],
                                                            "size": "m", "fill": "gray", "page": PAGE}
            x += bd["w"] + 80
        y += 900 + 40 + 640 + 260 + 120
    canvas_path.write_text(json.dumps(canvas, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"{len(BOARDS)} proposal boards written")


if __name__ == "__main__":
    main()
