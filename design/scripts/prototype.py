#!/usr/bin/env python3
"""Writes the prototype boards of phase 15.5 into design/prototype/ and their
entries into design/prototype/canvas.json (the Directions page is kept).

Every board is a macOS window of AIDesk (1440 × 900 unless the state needs
another size) built from the design system's components (`AIDesk.*`, mounted
with `x-import`), with a `theme` switch (light / dark) in its Tweaks. The data
are invented fixtures: projects, paths, sessions and output.

The boards are generated once and then kept as files: an edit made on the
canvas page is taken into the file, and this script is run again only for a
change that touches many boards (it overwrites them).

Usage: python3 design/scripts/prototype.py   (Python 3.9, standard library only)
"""

import datetime
import html
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[1] / "prototype"
W, H = 1440, 900


class Board:
    """One artboard: markup with `x-import`s, and the values its holes read."""

    def __init__(self):
        self.vals = {}

    def hole(self, value):
        key = f"v{len(self.vals)}"
        self.vals[key] = value
        return "{{" + key + "}}"

    def xi(self, comp, children="", **props):
        attrs = [f'component-from-global-scope="AIDesk.{comp}"']
        for name, value in props.items():
            if value is None:
                continue
            attr = name.rstrip("_").replace("_", "-")
            if value is True:
                attrs.append(f'{attr}="{{{{yes}}}}"')
            elif value is False:
                attrs.append(f'{attr}="{{{{no}}}}"')
            elif isinstance(value, str):
                attrs.append(f'{attr}="{html.escape(value, quote=True)}"')
            else:
                attrs.append(f'{attr}="{self.hole(value)}"')
        return f'<x-import {" ".join(attrs)}>{children}</x-import>'


def esc(text):
    return html.escape(text, quote=False)


# ---------- fixture data ----------

FOLDER = "~/work/lumen-shop"

STANDARD_TABS = [
    dict(agent="claude", title="Checkout totals", state="working", selected=True),
    dict(agent="codex", title="Fix flaky invoice test", state="waiting", unread=True),
    dict(agent="shell", title="Dev server", state="running"),
    dict(agent="claude", title="Price rounding", state="finished"),
    dict(agent="codex", title="Refund webhook", state="idle"),
    dict(agent="claude", title="Migrate coupons", state="turnFailed"),
]


def seg(text, cls=None, bold=False, **extra):
    s = {"t": text}
    if cls:
        s["c"] = cls
    if bold:
        s["b"] = True
    s.update(extra)
    return s


TALKING = [
    [seg("> ", "t8"), "Make the cart total use the new rounding rules and update the tests."],
    [],
    [seg("● ", "t2"), "I'll check how the totals are computed first."],
    [],
    [seg("● ", "t2"), seg("Read", bold=True), "(src/Cart/Totals.php)"],
    [seg("  ⎿  Read 142 lines", "t8")],
    [],
    [seg("● ", "t2"), seg("Update", bold=True), "(src/Cart/Totals.php)"],
    [seg("  ⎿  Updated src/Cart/Totals.php with 1 addition and 1 removal", "t8")],
    [seg("       56", "t8"), "        $sum = $this->subtotal() - $this->discount();"],
    {"segs": [seg("       57 -", "t1"), "      return round($sum, 2);"], "bg": "diff-deleted-background"},
    {"segs": [seg("       57 +", "t2"), "      return Money::round($sum, $this->currency);"], "bg": "diff-inserted-background"},
    [seg("       58", "t8"), "    }"],
    [],
    [seg("● ", "t2"), seg("Bash", bold=True), "(vendor/bin/phpunit tests/Cart)"],
    [seg("  ⎿  ", "t8"), seg("OK (48 tests, 131 assertions)", "t2")],
    [],
    [seg("✻ Checking the coupon path… ", "t5"), seg("(3m 12s · esc to interrupt)", "t8")],
    [],
    [seg("─" * 96, "t8")],
    [seg("> ", "t8"), seg(" ", cursor=True)],
    [seg("─" * 96, "t8")],
    [seg("  ⏵⏵ accept edits on (shift+tab to cycle)", "t8")],
]

CODEX_WAITING = [
    [seg("› ", "t8"), "The invoice test fails one run in ten. Find out why and fix it."],
    [],
    [seg("• ", "t6"), "Ran ", seg("vendor/bin/phpunit --repeat 20 tests/Invoice", "t4")],
    [seg("  └ ", "t8"), "Tests: 960, Failures: 87"],
    [],
    [seg("• ", "t6"), "The test reads ", seg("now()", "t4"), " twice; a second boundary between them changes the due date."],
    [],
    [seg("  Allow command?", bold=True)],
    [seg("  $ ", "t8"), "php artisan test --filter=InvoiceDueDate"],
    [],
    [seg("  ▌ ", "t3"), seg("1. Yes", bold=True), "   2. Yes, and don't ask again   3. No, tell Codex what to do differently"],
]

SHELL_OUTPUT = [
    [seg("~/work/lumen-shop ", "t4"), seg("main", "t5"), " $ php -S localhost:8080 -t public"],
    [seg("[Wed Oct 21 14:00:02 2026] PHP 8.3.12 Development Server (http://localhost:8080) started", "t8")],
    [seg("[Wed Oct 21 14:02:11 2026] [200]: GET /cart", "t8")],
    [seg("[Wed Oct 21 14:02:12 2026] [200]: GET /assets/app.css", "t8")],
    [seg("[Wed Oct 21 14:05:40 2026] [500]: POST /cart/coupon", "t1")],
]

RESTORED = [
    [seg("> ", "t8"), "Round the coupon discount the same way as the total."],
    [],
    [seg("● ", "t2"), seg("Update", bold=True), "(src/Cart/Coupon.php)"],
    [seg("  ⎿  Updated src/Cart/Coupon.php with 2 additions and 2 removals", "t8")],
    [],
    [seg("● ", "t2"), seg("Bash", bold=True), "(vendor/bin/phpunit tests/Cart)"],
    [seg("  ⎿  ", "t8"), seg("OK (51 tests, 139 assertions)", "t2")],
    [],
    [seg("● ", "t2"), "Both paths now use Money::round with the cart currency. The tests pass."],
]

PHP_LINES = [
    [seg("<?php", "keyword")],
    [],
    [seg("declare", "keyword"), "(strict_types=", seg("1", "number"), ");"],
    [],
    [seg("namespace", "keyword"), " Shop\\Cart;"],
    [],
    [seg("use", "keyword"), " Shop\\Money\\Money;"],
    [],
    [seg("final class", "keyword"), " Totals"],
    ["{"],
    ["    ", seg("private const", "keyword"), " ", seg("MAX_TOTAL", "constant"), " = ", seg("100000", "number"), ";"],
    [],
    ["    ", seg("/** The cart total, rounded with the cart currency. */", "doc-comment")],
    ["    ", seg("public function", "keyword"), " ", seg("total", "function"), "(): Money"],
    ["    {"],
    ["        $sum = $this->", seg("subtotal", "property"), "() - $this->", seg("discount", "property"), "();"],
    ["        ", seg("// keep the rounding of the currency, not two decimals", "comment")],
    ["        ", seg("return", "keyword"), " Money::round($sum, $this->", seg("currency", "property"), ");"],
    ["    }"],
    [],
    ["    ", seg("public function", "keyword"), " ", seg("label", "function"), "(): ", seg("string", "keyword")],
    ["    {"],
    ["        ", seg("return", "keyword"), " ", seg("'Total: '", "string"), " . $this->", seg("total", "function"), "()->", seg("format", "function"), "();"],
    ["    }"],
    ["}"],
]


# ---------- parts ----------

def attention_row(b, title, detail, time, state):
    return b.xi("ListRow", title=title, detail=detail, end=time, dot=state)


def slot(b, comp, style="flex: 1; min-height: 0; display: flex; flex-direction: column", **props):
    """A component that fills its slot: the `style` of an x-import places and sizes the slot."""
    return b.xi(comp, style=style, **props)


LUMEN = {"name": "lumen-shop", "detail": "6 sessions · 3 running", "working": True, "badge": {"count": 1, "kind": "warning"},
         "main": {"detail": "4 sessions · 2 running", "working": True},
         "worktrees": [{"branch": "fix-cart", "detail": "2 sessions · 1 waiting", "badge": {"count": 1, "kind": "warning"}}]}


def projects_data(attention, selected):
    busy = attention == "busy"
    lumen = json_copy(LUMEN)
    harbor = {"name": "harbor-api", "detail": "4 sessions · 1 running", "working": True}
    quill = {"name": "quill-cms", "detail": "3 sessions · 1 running"}
    if busy:
        harbor["badge"] = {"count": 1, "kind": "error"}
        quill["badge"] = {"count": 1, "kind": "info"}
    orbit = {"name": "orbit-docs", "detail": "2 sessions · 1 finished", "badge": {"count": 1, "kind": "success"}}
    data = {"pinned": [lumen, harbor],
            "groups": [{"title": "Clients", "projects": [quill, {"name": "atlas-billing", "detail": "no sessions"}]}],
            "projects": [orbit, {"name": "sandbox", "detail": "1 session"}]}
    if attention is None:
        for p in data["pinned"] + data["groups"][0]["projects"] + data["projects"]:
            p.pop("badge", None)
            p.pop("working", None)
            for w in p.get("worktrees", []):
                w.pop("badge", None)
            if "main" in p:
                p["main"].pop("working", None)
    for p in data["pinned"] + data["groups"][0]["projects"] + data["projects"]:
        if selected == p["name"]:
            if "worktrees" in p:
                p["main"]["selected"] = True
            else:
                p["selected"] = True
        for w in p.get("worktrees", []):
            if selected == p["name"] + "/" + w["branch"]:
                w["selected"] = True
    return data


def json_copy(value):
    return json.loads(json.dumps(value))


def sidebar(b, selected="lumen-shop", attention="standard", problem=None, width="var(--sidebar-width)"):
    """The left column: the projects island on top, the Attention island under it."""
    problem_html = f'<div style="flex: none">{problem}</div>' if problem else ""
    return (f'<div class="ad-column" style="width: {width}; flex: none">'
            + slot(b, "ProjectsIsland", **projects_data(attention, selected))
            + problem_html + attention_island(b, attention) + "</div>")


ATTENTION = {
    "standard": [{"title": "Fix flaky invoice test", "project": "lumen-shop", "worktree": "fix-cart", "state": "waiting", "reason": "needs permission", "time": "14:21"},
                 {"title": "Docs search", "project": "orbit-docs", "state": "finished", "time": "14:02"}],
    "busy": [{"title": "Fix flaky invoice test", "project": "lumen-shop", "worktree": "fix-cart", "state": "waiting", "reason": "needs permission", "time": "14:21"},
             {"title": "Schema check", "project": "harbor-api", "state": "turnFailed", "time": "14:24"},
             {"title": "Docs search", "project": "orbit-docs", "state": "finished", "time": "14:02"},
             {"title": "Theme tokens", "project": "quill-cms", "state": "idle", "reason": "marked by you", "time": "13:50"}],
}


def attention_island(b, attention):
    """Sessions that need the user, across every project, oldest first; one line when there are none."""
    return slot(b, "AttentionIsland", style="flex: none; display: flex; flex-direction: column",
                items=ATTENTION.get(attention or "", []))


def tab_row(b, tabs=None, count=24):
    tabs = STANDARD_TABS if tabs is None else tabs
    return b.xi("TabRow", "".join(b.xi("Tab", **t) for t in tabs), count=count, scroll_back=True)


def workspace(b, header, body, tabs=True, tab_list=None, count=24, extra_top="", style="flex: 1"):
    return (f'<section class="ad-island" aria-label="Workspace" style="{style}">'
            + (tab_row(b, tab_list, count) if tabs else "")
            + extra_top + header + body + "</section>")


def terminal(b, lines, flex=True):
    return b.xi("Terminal", lines=lines, style={"flex": 1} if flex else None)


def pane_header(b, title, **props):
    return b.xi("PaneHeader", title=title, **props)


def side_panel(b, tab=0, content="", header=True, folder=FOLDER, environment="Shared folder", width="var(--side-panel-width)"):
    head = ""
    if header:
        head = (f'<div style="padding: 4px 12px 8px; display: flex; flex-direction: column; gap: 2px">'
                f'<span><b style="font-weight: 600">lumen-shop</b> <span class="ad-muted">· {esc(environment)}</span></span>'
                f'<span class="ad-secondary ad-muted">{esc(folder)}</span></div>')
    return (f'<aside class="ad-island" aria-label="Side panel" style="width: {width}; flex: none">'
            f'<div style="padding: 10px 10px 6px">'
            + b.xi("SegmentedControl", label="Side panel", options=["Files", "Changes", "Session", "Timeline"], value=tab)
            + "</div>" + head + content + "</aside>")


def tree(b, selected="Totals.php", extra=None):
    nodes = [
        dict(kind="folder", name="src", open=True), dict(kind="folder", name="Cart", open=True, depth=1),
        dict(kind="file", name="Coupon.php", depth=2), dict(kind="file", name="Totals.php", depth=2),
        dict(kind="folder", name="Money", depth=1), dict(kind="folder", name="Orders", depth=1),
        dict(kind="folder", name="tests"), dict(kind="folder", name="vendor", dim=True),
        dict(kind="file", name="composer.json"), dict(kind="file", name="phpunit.xml"), dict(kind="file", name="README.md"),
    ]
    out = []
    for n in nodes:
        if n["name"] == selected:
            n["selected"] = True
        out.append(b.xi("TreeRow", **n))
    return (f'<div style="padding: 0 10px 6px">' + b.xi("Field", search=True, placeholder="Find File", shortcut="⌘P")
            + "</div>" + "".join(out) + (extra or ""))


def status_bar(b, left=f"Claude Code · {FOLDER}", dot="working", state="working · 3m 12s", right="5 sessions running"):
    return b.xi("StatusBar", left=left, dot=dot, state=state, right=right)


def window(b, top, body, status, width=W, height=H, inactive=False, overlay=""):
    return (f'<div data-theme="{{{{theme}}}}" class="ad-root" style="position: relative; width: {width}px; height: {height}px">'
            + b.xi("Window", top + f'<div class="ad-window-body">{body}</div>' + status,
                   width=width, height=height, inactive=inactive or None)
            + overlay + "</div>")


def top_bar(b, **props):
    props.setdefault("project", "lumen-shop")
    props.setdefault("folder", FOLDER)
    props.setdefault("branch", "main")
    return b.xi("TopBar", **props)


WAITING_BANNER = {"kind": "warning", "text": "Codex in lumen-shop is waiting for permission"}


# ---------- boards ----------

BOARDS = []


def board(file, title, group, w=W, h=H):
    def wrap(fn):
        BOARDS.append(dict(file=file, title=title, group=group, w=w, h=h, fn=fn))
        return fn
    return wrap


def main_window(b, size=(W, H)):
    body = (sidebar(b)
            + workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"),
                        terminal(b, TALKING))
            + side_panel(b, 0, tree(b)))
    return window(b, top_bar(b, attention=WAITING_BANNER), body, status_bar(b), width=size[0], height=size[1])


@board("Main.dc.html", "1.1 Main window · a talking agent", "window")
def _main(b):
    return main_window(b)


@board("Split.dc.html", "1.2 Split · two sessions, the right pane focused", "window")
def _split(b):
    left = workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"),
                     terminal(b, TALKING), tab_list=[dict(t, in_second_pane=True) if t["title"] == "Refund webhook" else t for t in STANDARD_TABS])
    right = ('<section class="ad-island" aria-label="Second pane" style="flex: 1">'
             + pane_header(b, "Codex · Refund webhook", folder=FOLDER, state="idle", state_text="ready", focused=True, picker_label="Refund webhook")
             + terminal(b, [[seg("› ", "t8"), "Add a test for a refund larger than the payment."], [],
                            [seg("• ", "t6"), "Added ", seg("tests/Refund/OverRefundTest.php", "t4")],
                            [seg("  └ ", "t8"), seg("OK (3 tests, 9 assertions)", "t2")], [],
                            [seg("› ", "t8"), seg(" ", cursor=True)]]) + "</section>")
    body = sidebar(b) + left + right
    return window(b, top_bar(b, split=True, side_panel=False), body, status_bar(b, left=f"Codex · {FOLDER}", dot="idle", state="ready"))


@board("Minimum.dc.html", "1.3 Minimum size · 1000 × 680", "window", 1000, 680)
def _minimum(b):
    return main_window(b, (1000, 680))


@board("Panels-Hidden.dc.html", "1.4 Projects and side panel hidden", "window")
def _hidden(b):
    body = workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"),
                     terminal(b, TALKING))
    return window(b, top_bar(b, sidebar=False, side_panel=False), body, status_bar(b))


def session_popup(b, query, rows, counts=(24, 18, 6), filter_on=0, width=640, label="All sessions"):
    filters = "".join(
        f'<button type="button" class="ad-filter{" is-on" if i == filter_on else ""}">{name} {n}</button>'
        for i, (name, n) in enumerate(zip(("All", "Open", "History"), counts)))
    return b.xi("Popup", (
        '<div class="ad-popup-head">' + b.xi("Field", search=True, value=query or None, placeholder="Search sessions", focused=True)
        + f'<div class="ad-hrow" style="gap: 4px">{filters}</div></div>'
        + '<div class="ad-popup-columns"><span>Session</span><span>Environment</span><span>State</span><span>Last activity</span></div>'
        + '<div style="padding: 4px 0">' + "".join(rows) + "</div>"), label=label, width=width)


@board("Popup-All.dc.html", "2.1 All 24 (⌘E) · the project's sessions", "popups")
def _popup_all(b):
    rows = [
        b.xi("SessionRow", agent="claude", title="Checkout totals", state="working", environment="Shared folder", state_text="working", time="Working since 14:02"),
        b.xi("SessionRow", agent="codex", title="Fix flaky invoice test", state="waiting", unread=True, environment="Shared folder", state_text="needs permission", time="Waiting since 14:21", selected=True),
        b.xi("SessionRow", agent="shell", title="Dev server", state="running", environment="Shared folder", state_text="running", time="Started 14:00"),
        b.xi("SessionRow", agent="claude", title="Price rounding", state="finished", environment="Worktree · fix-cart", state_text="task finished", time="Today, 13:40"),
        b.xi("SessionRow", agent="codex", title="Refund webhook", state="idle", environment="Shared folder", state_text="ready", time="Ready since 13:12"),
        b.xi("SessionRow", agent="claude", title="Migrate coupons", state="turnFailed", environment="Shared folder", state_text="turn failed", time="Today, 12:55"),
        b.xi("SessionRow", agent="claude", title="Invoice PDF layout", state="ended", environment="Worktree · pdf", state_text="interrupted", time="Yesterday, 18:20"),
        b.xi("SessionRow", agent="shell", title="Queue worker", state="ended", environment="Shared folder", state_text="exited", time="Yesterday, 17:02"),
    ]
    popup = f'<div style="position: absolute; left: 700px; top: 82px">{session_popup(b, "", rows)}</div>'
    body = (sidebar(b) + workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"), terminal(b, TALKING))
            + side_panel(b, 0, tree(b)))
    return window(b, top_bar(b), body, status_bar(b), overlay=popup)


@board("Popup-Search.dc.html", "2.2 Search projects and sessions (⌘K)", "popups")
def _popup_search(b):
    rows = [
        b.xi("SessionRow", agent="claude", title="lumen-shop", state="running", environment="Project · ~/work/lumen-shop", state_text="6 sessions", time="Opened 14:02"),
        b.xi("SessionRow", agent="claude", title="Price rounding", state="finished", environment="lumen-shop · fix-cart", state_text="task finished", time="Today, 13:40", selected=True),
        b.xi("SessionRow", agent="claude", title="Coupon totals", state="ended", environment="quill-cms · Shared folder", state_text="exited", time="Mon, 19 Oct", note="Note · rounding of coupons, check with the shop"),
        b.xi("SessionRow", agent="codex", title="Rounding helper", state="idle", environment="harbor-api · Shared folder", state_text="ready", time="Ready since 11:05"),
    ]
    popup = f'<div style="position: absolute; left: 10px; top: 80px">{session_popup(b, "round", rows, counts=(4, 3, 1), width=680, label="Search projects and sessions")}</div>'
    body = (sidebar(b) + workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"), terminal(b, TALKING))
            + side_panel(b, 0, tree(b)))
    return window(b, top_bar(b), body, status_bar(b), overlay=popup)


@board("New-Session-Menu.dc.html", "2.3 + Session · shared folder and worktrees", "popups")
def _menu(b):
    menu = b.xi("Menu", sections=[
        {"title": "Shared folder", "items": [{"label": "Shell"}, {"label": "Claude Code", "hover": True}, {"label": "Codex"}]},
        {"title": "Worktrees", "items": [{"label": "Worktree · fix-cart (fix/cart)", "submenu": True}, {"label": "Worktree · old-api (old/api) — folder not found", "disabled": True}]},
        {"items": [{"label": "New Session in Worktree…"}]}])
    overlay = f'<div style="position: absolute; right: 70px; top: 38px">{menu}</div>'
    body = (sidebar(b) + workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"), terminal(b, TALKING))
            + side_panel(b, 0, tree(b)))
    return window(b, top_bar(b), body, status_bar(b), overlay=overlay)


@board("Attention.dc.html", "3.1 Attention · section, banner, tab rings, project badges", "attention")
def _attention(b):
    tabs = [
        dict(agent="codex", title="Fix flaky invoice test", state="waiting", unread=True, selected=True),
        dict(agent="claude", title="Checkout totals", state="working"),
        dict(agent="claude", title="Price rounding", state="finished", unread=True),
        dict(agent="shell", title="Dev server", state="running"),
        dict(agent="claude", title="Migrate coupons", state="turnFailed"),
    ]
    body = (sidebar(b, attention="busy")
            + workspace(b, pane_header(b, "Codex · Fix flaky invoice test", folder=FOLDER, state="waiting", unread=True, state_text="waiting for permission"),
                        terminal(b, CODEX_WAITING), tab_list=tabs)
            + side_panel(b, 0, tree(b)))
    return window(b, top_bar(b, attention={"kind": "error", "text": "Claude Code in harbor-api failed its turn"}), body,
                  status_bar(b, left=f"Codex · {FOLDER}", dot="waiting", state="waiting for permission", right="6 sessions running"))


@board("Notification.dc.html", "3.2 macOS notification · AIDesk in the background", "attention")
def _notification(b):
    overlay = ('<div style="position: absolute; right: 16px; top: 14px">'
               + b.xi("Notification", title="Codex is waiting for permission", body="Fix flaky invoice test · lumen-shop") + "</div>")
    body = (sidebar(b) + workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"), terminal(b, TALKING))
            + side_panel(b, 0, tree(b)))
    return window(b, top_bar(b, attention=WAITING_BANNER), body, status_bar(b), inactive=True, overlay=overlay)


def history_banner(b, kind, title, text, actions):
    return f'<div style="padding: 8px 10px 0">{b.xi("Banner", text, kind=kind, title=title, actions=actions)}</div>'


@board("History.dc.html", "4.1 History · read-only output of an earlier run", "history")
def _history(b):
    banner = history_banner(b, "info", "History · read-only output of an earlier run",
                            "Started 21 October 2026 at 11:02:10 · ended at 11:31:44 · exited with code 0 · 1.2 MB recorded · showing the newest 2500 lines",
                            [{"label": "Resume Claude Code", "prominent": True}, "New Run", "Earlier Output"])
    tabs = [dict(t, selected=t["title"] == "Price rounding") for t in STANDARD_TABS]
    tabs[3]["state"] = "ended"
    body = (sidebar(b)
            + workspace(b, pane_header(b, "Claude Code · Price rounding", folder=FOLDER, state="ended", state_text="exited",
                                       chip={"kind": "info", "text": "History"}), banner + terminal(b, RESTORED), tab_list=tabs)
            + side_panel(b, 0, tree(b)))
    return window(b, top_bar(b), body, status_bar(b, left=f"Claude Code · {FOLDER}", dot="ended", state="exited · history"))


@board("History-Interrupted.dc.html", "4.2 Interrupted run, and a resumed one beside it", "history")
def _interrupted(b):
    left = ('<section class="ad-island" aria-label="Workspace" style="flex: 1">' + tab_row(b)
            + pane_header(b, "Claude Code · Invoice PDF layout", folder="~/work/lumen-shop.worktrees/pdf", state="ended", state_text="interrupted")
            + history_banner(b, "warning", "History · read-only output of an earlier run",
                             "The app ended while this run was live: the recording stops where the app stopped. Started 20 October 2026 at 18:02:40 · 640 KB recorded",
                             [{"label": "Resume Claude Code", "prominent": True}, "New Run"])
            + terminal(b, RESTORED[:5]) + "</section>")
    right = ('<section class="ad-island" aria-label="Second pane" style="flex: 1">'
             + pane_header(b, "Codex · Refund webhook", folder=FOLDER, state="working", state_text="working · 0m 41s", focused=True,
                           chip={"kind": "info", "text": "Resumed"})
             + terminal(b, [[seg("$ ", "t8"), "codex resume 0199a3c2-7f1e-7b40-9c55-3f2a8d4e6b10"], [],
                            [seg("› ", "t8"), "Continue: the refund over the payment amount."], [],
                            [seg("• ", "t6"), "Reading ", seg("src/Refund/Refunds.php", "t4")]]) + "</section>")
    return window(b, top_bar(b, split=True, side_panel=False), sidebar(b) + left + right,
                  status_bar(b, left=f"Codex · {FOLDER}", dot="working", state="working · 0m 41s · resumed"))


@board("Resume-Refused.dc.html", "4.3 Resume refused by the CLI", "history")
def _refused(b):
    banner = history_banner(b, "warning", "Resume failed · read-only output",
                            "The resume did not start: Claude Code exited with code 1 after 2 s, before it reported anything. The CLI's own message is in the output below. New Run starts a new conversation.",
                            [{"label": "New Run", "prominent": True}])
    body = (sidebar(b)
            + workspace(b, pane_header(b, "Claude Code · Price rounding", folder=FOLDER, state="launchFailed", state_text="resume failed"),
                        banner + terminal(b, [[seg("$ ", "t8"), "claude --resume 5b1e9c0a-1f0e-4a8e-9a51-2d8f6c7e3b14"],
                                              [seg("No conversation found with session ID: 5b1e9c0a-1f0e-4a8e-9a51-2d8f6c7e3b14", "t1")]]))
            + side_panel(b, 0, tree(b)))
    return window(b, top_bar(b), body, status_bar(b, left=f"Claude Code · {FOLDER}", dot="launchFailed", state="resume failed · exited 1"))


def editor_island(b, mode, actions, code_props, banner="", status=None, tabs=None, height="46%"):
    tabs = tabs or [dict(title="Totals.php", dirty=mode == "unsaved", selected=True, closable=True), dict(title="Coupon.php", dirty=False, closable=True)]
    row = ('<div class="ad-tabrow" role="tablist" aria-label="Files">'
           + "".join(b.xi("Tab", **t) for t in tabs) + '<span class="ad-spacer"></span>'
           + b.xi("IconButton", icon="chevron.down", label="Hide Editor", small=True) + "</div>")
    return (f'<section class="ad-island" aria-label="Editor" style="height: {height}; flex: none">' + row
            + b.xi("EditorBar", path="src/Cart/Totals.php", mode=mode, actions=actions) + banner
            + b.xi("CodeView", **code_props, style={"flex": 1})
            + b.xi("EditorStatus", items=status or ["PHP", "UTF-8", "LF", "142 lines", "Saved 14:04:05"]) + "</section>")


def files_window(b, editor, panel_content=None, terminal_lines=None):
    centre = ('<div class="ad-column" style="flex: 1">' + editor
              + workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"),
                          terminal(b, terminal_lines or TALKING[14:])) + "</div>")
    return window(b, top_bar(b), sidebar(b) + centre + side_panel(b, 0, panel_content or tree(b)), status_bar(b))


@board("Files-Editor.dc.html", "5.1 Tree and the editor, read-only", "files")
def _files(b):
    return files_window(b, editor_island(b, "read-only", ["Edit"], dict(lines=PHP_LINES, start=1, caret=False)))


@board("Find-File.dc.html", "5.2 Find File (⌘P)", "files")
def _find(b):
    results = "".join(b.xi("ListRow", title=t, detail=d, icon="doc", selected=s or None) for t, d, s in [
        ("Totals.php", "src/Cart", True), ("TotalsTest.php", "tests/Cart", False), ("OrderTotals.php", "src/Orders", False),
        ("totals.blade.php", "resources/views/cart", False)])
    panel = ('<div style="padding: 0 10px 6px">' + b.xi("Field", search=True, value="totl", focused=True) + "</div>"
             + '<div class="ad-secondary ad-faint" style="padding: 2px 14px 4px">4 files · generated folders skipped</div>' + results)
    return files_window(b, editor_island(b, "read-only", ["Edit"], dict(lines=PHP_LINES, start=1, caret=False)), panel)


@board("Editor-Unsaved.dc.html", "5.3 Editing · unsaved", "files")
def _unsaved(b):
    lines = [list(l) for l in PHP_LINES]
    lines[16] = ["        ", seg("// round with the currency of the cart", "comment")]
    return files_window(b, editor_island(b, "unsaved", ["Revert", {"label": "Save", "prominent": True}, "Done"],
                                         dict(lines=lines, start=1, caret_line=17), status=["PHP", "UTF-8", "LF", "142 lines", "Editing · unsaved"]))


@board("Editor-Conflict.dc.html", "5.4 The file changed on disk", "files")
def _conflict(b):
    banner = ('<div style="padding: 8px 10px 0">' + b.xi("Banner", "Another program changed it after it was opened. Your changes are kept here and the file on disk is not written.",
                                                          kind="warning", title="The file changed on disk", actions=["Reload from Disk", "Overwrite"]) + "</div>")
    return files_window(b, editor_island(b, "unsaved", ["Revert", {"label": "Save", "prominent": True, "disabled": True}, "Done"],
                                         dict(lines=PHP_LINES[8:], start=9, caret_line=17), banner=banner, height="52%"))


@board("Large-File.dc.html", "5.5 A large file without highlighting", "files")
def _large(b):
    log = [[f"[2026-10-21 0{(i // 10) % 10}:{(i * 7) % 60:02d}:{(i * 13) % 60:02d}] production.INFO: order {48210 + i} paid · 1 item · EUR {12 + i % 40}.90"] for i in range(18)]
    banner = ('<div style="padding: 8px 10px 0">' + b.xi("Banner", "The file is 38.4 MB: only its first 1 MB is shown, read-only. Show in Finder opens it elsewhere.",
                                                          kind="info", title="Large file: only the start is shown", actions=["Show in Finder"]) + "</div>")
    tabs = [dict(title="laravel.log", dirty=False, selected=True, closable=True), dict(title="Totals.php", dirty=False, closable=True)]
    editor = editor_island(b, "read-only", [], dict(lines=log, start=1, caret=False), banner=banner, tabs=tabs,
                           status=["Plain text", "UTF-8", "LF", "first 1 MB of 38.4 MB", "Highlighting off above 1 MB"], height="52%")
    return files_window(b, editor.replace("src/Cart/Totals.php", "storage/logs/laravel.log"))


def changes_panel(b):
    rows = (b.xi("SectionHeader", "Conflicts", count=1) + b.xi("ChangeRow", kind="conflict", name="Orders.php", folder="src/Orders")
            + b.xi("SectionHeader", "Staged", count=1) + b.xi("ChangeRow", kind="added", name="Money.php", folder="src/Money")
            + b.xi("SectionHeader", "Changes", count=3) + b.xi("ChangeRow", kind="modified", name="Totals.php", folder="src/Cart", selected=True)
            + b.xi("ChangeRow", kind="renamed", name="Coupons.php", old_name="Coupon.php", folder="src/Cart")
            + b.xi("ChangeRow", kind="deleted", name="Round.php", folder="src/Util")
            + b.xi("SectionHeader", "Untracked", count=1) + b.xi("ChangeRow", kind="untracked", name="notes.md", folder=""))
    head = ('<div class="ad-hrow" style="padding: 0 12px 8px; gap: 6px"><span class="ad-secondary ad-muted">'
            + "main · ↑2 ↓0 · 6 changes</span>" + '<span class="ad-spacer"></span>'
            + b.xi("IconButton", icon="arrow.clockwise", label="Refresh Changes", small=True)
            + b.xi("IconButton", icon="eye", label="View Options", menu=True, small=True) + "</div>")
    return head + rows


@board("Changes-Diff.dc.html", "6.1 Changes tab and a diff", "git")
def _changes(b):
    diff = [
        {"kind": "hunk", "text": "@@ -12,9 +12,10 @@ final class Totals"},
        {"old": 12, "new": 12, "text": "    private const MAX_TOTAL = 100000;"},
        {"old": 13, "new": 13, "text": ""},
        {"old": 14, "kind": "del", "segments": ["    ", seg("/** The cart total, rounded to two decimals. */", "doc-comment")]},
        {"new": 14, "kind": "add", "segments": ["    ", seg("/** The cart total, rounded with the cart currency. */", "doc-comment")]},
        {"old": 15, "new": 15, "text": "    public function total(): Money"},
        {"old": 16, "new": 16, "text": "    {"},
        {"old": 17, "kind": "del", "segments": ["        ", seg("return", "keyword"), " round($this->subtotal() - $this->discount(), ", seg("2", "number"), ");"]},
        {"new": 17, "kind": "add", "segments": ["        $sum = $this->subtotal() - $this->discount();"]},
        {"new": 18, "kind": "add", "segments": ["        ", seg("return", "keyword"), " Money::round($sum, $this->", seg("currency", "property"), ");"]},
        {"old": 18, "new": 19, "text": "    }"},
    ]
    tabs = [dict(title="Totals.php · changes", icon="plus.forwardslash.minus", dirty=False, selected=True, closable=True), dict(title="Coupon.php", dirty=False, closable=True)]
    row = ('<div class="ad-tabrow" role="tablist" aria-label="Files">' + "".join(b.xi("Tab", **t) for t in tabs) + "</div>")
    editor = ('<section class="ad-island" aria-label="Editor" style="height: 50%; flex: none">' + row
              + b.xi("EditorBar", path="src/Cart/Totals.php", mode="diff", actions=["Open File"]) + b.xi("DiffView", lines=diff, style={"flex": 1})
              + b.xi("EditorStatus", items=["PHP", "+3 −2 lines"]) + "</section>")
    centre = ('<div class="ad-column" style="flex: 1">' + editor
              + workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="finished", state_text="task finished · took 6m 40s"), terminal(b, TALKING[14:17])) + "</div>")
    return window(b, top_bar(b), sidebar(b) + centre + side_panel(b, 1, changes_panel(b)), status_bar(b, dot="finished", state="task finished · took 6m 40s"))


def git_state_window(b, banner, top_props=None, header_folder=FOLDER, environment="Shared folder"):
    content = f'<div style="padding: 4px 10px">{banner}</div>'
    body = (sidebar(b) + workspace(b, pane_header(b, "Shell · Notes", folder=header_folder, state="running", state_text="running"),
                                   terminal(b, [[seg(header_folder + " ", "t4"), "$ ls"], ["drafts  exports  README.md"]]),
                                   tab_list=[dict(agent="shell", title="Notes", state="running", selected=True)], count=1)
            + side_panel(b, 1, content, folder=header_folder, environment=environment))
    return window(b, top_bar(b, **(top_props or {})), body, status_bar(b, left=f"Shell · {header_folder}", dot="running", state="running", right="1 session running"))


@board("Changes-Grouped.dc.html", "6.1b Changes grouped by directory · view options", "git")
def _changes_grouped(b):
    rows = (b.xi("SectionHeader", "Conflicts", count=1) + b.xi("TreeRow", kind="folder", name="src/Orders", open=True)
            + b.xi("ChangeRow", kind="conflict", name="Orders.php", depth=1)
            + b.xi("SectionHeader", "Staged", count=1) + b.xi("TreeRow", kind="folder", name="src/Money", open=True)
            + b.xi("ChangeRow", kind="added", name="Money.php", depth=1)
            + b.xi("SectionHeader", "Changes", count=3) + b.xi("TreeRow", kind="folder", name="src", open=True)
            + b.xi("TreeRow", kind="folder", name="Cart", open=True, depth=1)
            + b.xi("ChangeRow", kind="renamed", name="Coupons.php", old_name="Coupon.php", depth=2)
            + b.xi("ChangeRow", kind="modified", name="Totals.php", depth=2, selected=True)
            + b.xi("TreeRow", kind="folder", name="Util", open=True, depth=1)
            + b.xi("ChangeRow", kind="deleted", name="Round.php", depth=2)
            + b.xi("SectionHeader", "Untracked", count=1) + b.xi("ChangeRow", kind="untracked", name="notes.md"))
    head = ('<div class="ad-hrow" style="padding: 0 8px 8px 12px; gap: 2px"><span class="ad-secondary ad-muted">'
            + "main · ↑2 ↓0 · 6 changes</span>" + '<span class="ad-spacer"></span>'
            + b.xi("IconButton", icon="arrow.clockwise", label="Refresh Changes", small=True)
            + b.xi("IconButton", icon="eye", label="View Options", menu=True, small=True, on=True, pressed=True) + "</div>")
    menu = b.xi("Menu", style={"minWidth": 200}, sections=[{"title": "Group By", "items": [{"label": "Directory", "checked": True, "hover": True}]}])
    overlay = f'<div style="position: absolute; left: 1200px; top: 158px">{menu}</div>'
    centre = workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="finished", state_text="task finished · took 6m 40s"), terminal(b, TALKING[14:17]))
    return window(b, top_bar(b), sidebar(b) + centre + side_panel(b, 1, head + rows), status_bar(b, dot="finished", state="task finished · took 6m 40s"), overlay=overlay)


@board("No-Git.dc.html", "6.2 A folder without Git", "git")
def _nogit(b):
    return git_state_window(b, b.xi("Banner", "Changes and diffs appear when the folder is in a Git repository. AIDesk never runs git init.",
                                    kind="info", title="This folder is not in a Git repository."),
                            top_props=dict(project="sandbox", folder="~/work/sandbox", branch=None), header_folder="~/work/sandbox")


@board("Folder-Gone.dc.html", "6.3 A worktree whose folder is gone", "git")
def _gone(b):
    folder = "~/work/lumen-shop.worktrees/old-api"
    return git_state_window(b, b.xi("Banner", f"{folder} was deleted or moved outside AIDesk. Nothing is recreated; its sessions and open files stay as they are. A removed worktree's record goes with git worktree prune in a terminal.",
                                    kind="warning", title="The folder is gone"),
                            top_props=dict(environment="Worktree · old-api", folder=folder, branch=None, missing=True), header_folder=folder, environment="Worktree · old-api")


@board("Worktree-Sheet.dc.html", "6.4 Worktree chip and New Session in Worktree…", "git")
def _sheet(b):
    sheet = ('<div class="ad-sheet" role="dialog" aria-label="New Session in a Worktree" style="width: 520px">'
             '<div style="font-weight: 600">New Session in a Worktree</div>'
             + b.xi("SegmentedControl", label="Agent", options=["Shell", "Claude Code", "Codex"], value=1)
             + b.xi("SegmentedControl", label="Worktree", options=["Existing worktree", "New worktree"], value=1)
             + '<div class="ad-hrow ad-native" style="gap: 8px"><span class="ad-label">Branch</span>'
             + b.xi("SegmentedControl", label="Branch", options=["New branch", "Existing branch"], value=0) + "</div>"
             + b.xi("Field", label="New branch", value="fix/coupon-rounding")
             + b.xi("Field", label="Based on", value="main")
             + b.xi("Field", label="Folder of the new worktree", value="~/work/lumen-shop.worktrees/main", error="The folder is already a worktree (main).")
             + '<div class="ad-hrow ad-native" style="justify-content: flex-end; gap: 8px">'
             + b.xi("Button", "Cancel") + b.xi("Button", "Create and Start", prominent=True, disabled=True) + "</div></div>")
    overlay = f'<div style="position: absolute; left: 460px; top: 46px">{sheet}</div>'
    folder = "~/work/lumen-shop.worktrees/fix-cart"
    body = (sidebar(b, selected="lumen-shop/fix-cart") + workspace(b, pane_header(b, "Claude Code · Price rounding", folder=folder, state="finished", state_text="task finished · took 4m 05s"),
                                   terminal(b, RESTORED), tab_list=[dict(t, selected=t["title"] == "Price rounding") for t in STANDARD_TABS])
            + side_panel(b, 0, tree(b), folder=folder, environment="Worktree · fix-cart"))
    return window(b, top_bar(b, environment="Worktree · fix-cart", folder=folder, branch="fix/cart"), body,
                  status_bar(b, left=f"Claude Code · {folder}", dot="finished", state="task finished · took 4m 05s"), overlay=overlay)


@board("Worktree-Menu.dc.html", "6.5 Worktree menu · hidden worktrees · removing", "git")
def _worktree_menu(b):
    """Gate 3 (the user, 2026-10-22): a row switches to its environment; the
    right-click menu; hidden worktrees behind the project's eye; a removal
    under way."""
    data = projects_data("standard", "lumen-shop/fix-cart")
    lumen = data["pinned"][0]
    lumen["selected"] = True
    lumen["inactive"] = True
    lumen["hiddenCount"] = 1
    lumen["showHidden"] = True
    lumen["worktrees"][0]["hover"] = True
    lumen["worktrees"] += [{"branch": "old-api", "detail": "no sessions", "hidden": True},
                           {"branch": "spike-search", "detail": "no sessions", "removing": True}]
    left = ('<div class="ad-column" style="width: var(--sidebar-width); flex: none">'
            + slot(b, "ProjectsIsland", **data) + attention_island(b, "standard") + "</div>")
    menu = b.xi("Menu", style={"minWidth": 250}, sections=[
        {"items": [{"label": "New Session Here", "submenu": True}]},
        {"items": [{"label": "New Branch from “fix-cart”…"}, {"label": "New Worktree from “fix-cart”…"}]},
        {"items": [{"label": "Show in Finder"}, {"label": "Copy Path"}, {"label": "Copy Branch Name"}]},
        {"items": [{"label": "Hide"}, {"label": "Remove Worktree…", "hover": True}]}])
    overlay = f'<div style="position: absolute; left: 190px; top: 180px">{menu}</div>'
    folder = "~/work/lumen-shop.worktrees/fix-cart"
    body = (left + workspace(b, pane_header(b, "Claude Code · Price rounding", folder=folder, state="finished", state_text="task finished · took 4m 05s"),
                             terminal(b, RESTORED), tab_list=[dict(t, selected=t["title"] == "Price rounding") for t in STANDARD_TABS])
            + side_panel(b, 0, tree(b), folder=folder, environment="Worktree · fix-cart"))
    return window(b, top_bar(b, environment="Worktree · fix-cart", folder=folder, branch="fix/cart"), body,
                  status_bar(b, left=f"Claude Code · {folder}", dot="finished", state="task finished · took 4m 05s"), overlay=overlay)


def timeline_rows(b, selected=2, query=None):
    rows = [
        dict(category="session", title="Session created", detail="Claude Code in the shared folder", source="AIDesk · confirmed", time="14:01:58"),
        dict(category="run", title="Run started", detail="claude · pid 48213", source="AIDesk · confirmed", time="14:02:00"),
        dict(category="task", title="Task started", detail="prompt submitted", source="hook · confirmed", time="14:02:10"),
        dict(category="input", title="Return pressed", source="AIDesk · confirmed", time="14:02:10"),
        dict(category="output", title="Output", detail="14:02:11–14:05:20", source="AIDesk · confirmed", time="14:02:11"),
        dict(category="attention", title="Waiting for permission", detail="Bash(vendor/bin/phpunit tests/Cart)", source="hook · confirmed", time="14:03:02", warning="Reported 40 s late; nothing changed"),
        dict(category="note", title="Note", detail="Coupons still round half up — check with the shop", source="you · confirmed", time="14:04:30"),
        dict(category="output", title="Output", detail="14:05:21–now", source="AIDesk · confirmed", time="14:05:21"),
    ]
    if query:
        rows = [r for r in rows if query in (r["title"] + r.get("detail", "")).lower()]
    out = b.xi("DayHeader", "Wednesday, 21 October 2026 · GMT+3")
    for i, r in enumerate(rows):
        out += b.xi("TimelineRow", selected=(i == selected) or None, **r)
    return out


@board("Timeline.dc.html", "7.1 Timeline · summary, days, rows, task time", "timeline")
def _timeline(b):
    summary = b.xi("Facts", items=[["Last output", "Today, 14:05:20"], ["Last input", "Today, 14:02:10"], ["Last task event", "Task started · 14:02:10"]])
    details = ('<div style="border-top: 1px solid var(--separator); margin-top: 6px">'
               + b.xi("Facts", items=[["task", "started 14:02:10 · working 3m 12s · hook · confirmed"], ["time", "21 October 2026 at 14:02:10 GMT+3 · 11:02:10 UTC"], ["received", "14:02:10"]])
               + '<div class="ad-hrow ad-native" style="padding: 0 12px 10px; gap: 6px">' + b.xi("Button", "Show in History", small=True)
               + b.xi("IconButton", icon="square.and.pencil", label="Add Note", small=True) + "</div></div>")
    content = (summary + '<div style="padding: 0 10px 4px">' + b.xi("Field", search=True, placeholder="Search the timeline") + "</div>"
               + timeline_rows(b) + details)
    body = (sidebar(b) + workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"), terminal(b, TALKING))
            + side_panel(b, 3, content, header=False, width="320px"))
    return window(b, top_bar(b), body, status_bar(b))


@board("Timeline-Note.dc.html", "7.2 Timeline search and a note", "timeline")
def _timeline_note(b):
    composer = ('<div style="border-top: 1px solid var(--separator); margin-top: 6px; padding: 10px 12px; display: flex; flex-direction: column; gap: 8px">'
                '<span class="ad-secondary ad-muted">Note about the task started 14:02:10</span>'
                + b.xi("Field", value="Coupons still round half up — check with the shop", focused=True)
                + '<div class="ad-hrow ad-native" style="gap: 6px; justify-content: flex-end">' + b.xi("Button", "Cancel", small=True)
                + b.xi("Button", "Save Note", small=True, prominent=True) + "</div></div>")
    content = ('<div style="padding: 8px 10px 4px">' + b.xi("Field", search=True, value="coupon") + "</div>"
               + timeline_rows(b, selected=0, query="coupon") + composer)
    body = (sidebar(b) + workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"), terminal(b, TALKING))
            + side_panel(b, 3, content, header=False, width="320px"))
    return window(b, top_bar(b), body, status_bar(b))


@board("Settings.dc.html", "8.1 Settings (⌘,)", "rest", 720, 720)
def _settings(b):
    form = ('<div class="ad-form" style="padding: 20px 24px">'
            + b.xi("SettingsGroup", title="Agent events", rows=[{"label": "Claude Code hooks", "toggle": True}, {"label": "Codex hooks", "toggle": True}])
            + '<p class="ad-secondary ad-muted" style="margin: -4px 4px 0">Added with --settings and -c to the sessions AIDesk starts; ~/.claude and ~/.codex are not changed. Applies to sessions started from now on.</p>'
            + b.xi("SettingsGroup", title="Attention", rows=[{"label": "Notify when an agent waits or finishes", "toggle": True}, {"label": "Play a sound", "toggle": True}, {"label": "Show the count on the Dock icon", "toggle": True}])
            + b.xi("SettingsGroup", title="Terminal", rows=[{"label": "Font size", "value": "12 pt   −  +"}])
            + b.xi("SettingsGroup", title="Terminal history", rows=[{"label": "Keep at most", "value": "2 GB ⌄"}, {"label": "Used now", "value": "184 MB"}])
            + '<p class="ad-secondary ad-muted" style="margin: -4px 4px 0">What the terminals show is recorded on this Mac only, readable by your user only. The oldest recordings go first when the limit is reached.</p>'
            + "</div>")
    return (f'<div data-theme="{{{{theme}}}}" class="ad-root" style="width: 720px; height: 720px">'
            + b.xi("Window", '<div class="ad-topbar" style="justify-content: center; position: relative">'
                   '<span class="ad-lights" style="position: absolute; left: 14px" aria-hidden="true"><span></span><span></span><span></span></span>'
                   '<b style="font-weight: 600">Settings</b></div>'
                   + f'<div class="ad-native" style="flex: 1; background: var(--island-background)">{form}</div>', width=720, height=720)
            + "</div>")


@board("Appearance-Menu.dc.html", "8.2 View → Appearance", "rest")
def _appearance(b):
    bar = ('<div class="ad-native" style="position: absolute; left: 0; right: 0; top: 0; height: 24px; display: flex; gap: 18px; align-items: center; padding: 0 14px; '
           'background: var(--n-menu); font-size: 13px; color: var(--n-text); box-shadow: 0 0.5px 0 var(--n-border)"><b>AIDesk</b><span>File</span><span>Edit</span>'
           '<span style="background: var(--accent); color: var(--text-on-accent); padding: 0 6px; border-radius: 4px">View</span><span>Session</span><span>Project</span><span>Window</span><span>Help</span></div>')
    view = b.xi("Menu", sections=[{"items": [{"label": "Show Projects", "shortcut": "⌃⌘S"}, {"label": "Show Side Panel", "shortcut": "⌘B"}, {"label": "Show Changes"}, {"label": "Show Timeline"}, {"label": "Hide Editor"}]},
                                  {"items": [{"label": "Bigger", "shortcut": "⌘+"}, {"label": "Smaller", "shortcut": "⌘−"}, {"label": "Actual Size", "shortcut": "⌘0"}]},
                                  {"items": [{"label": "Appearance", "submenu": True, "hover": True}]}])
    sub = b.xi("Menu", sections=[{"items": [{"label": "✓  System"}, {"label": "     Light"}, {"label": "     Dark"}]}], style={"minWidth": 150})
    overlay = (bar + f'<div style="position: absolute; left: 160px; top: 26px">{view}</div>'
               + f'<div style="position: absolute; left: 384px; top: 228px">{sub}</div>')
    body = (sidebar(b) + workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"), terminal(b, TALKING))
            + side_panel(b, 0, tree(b)))
    win = window(b, top_bar(b), body, status_bar(b), width=W, height=H - 30)
    return (f'<div data-theme="{{{{theme}}}}" class="ad-root" style="position: relative; width: {W}px; height: {H}px; background: var(--inset-background)">'
            f'<div style="position: absolute; left: 0; top: 30px">{win}</div>{overlay}</div>')


@board("First-Launch.dc.html", "8.3 First launch · no projects", "rest")
def _first(b):
    empty = ('<section class="ad-island" aria-label="Workspace" style="flex: 1; align-items: center; justify-content: center; gap: 10px">'
             + b.xi("Icon", name="folder.badge.plus", size=40, style={"color": "var(--text-muted)"})
             + '<div class="empty-title" style="font-size: 15px; line-height: 20px">Add a project folder to start</div>'
             + '<div class="ad-muted">Sessions start in the project\'s folder: a shell, Claude Code or Codex.</div>'
             + '<div class="ad-native" style="margin-top: 6px">' + b.xi("Button", "Add Project…", prominent=True) + "</div></section>")
    side = ('<div class="ad-column" style="width: var(--sidebar-width); flex: none">'
            '<nav class="ad-island" aria-label="Projects" style="flex: 1">' + b.xi("SearchButton")
            + b.xi("SectionHeader", "Projects") + '<div class="ad-secondary ad-faint" style="padding: 4px 14px">No projects yet.</div>'
            + '<div style="flex: 1"></div>' + b.xi("ListRow", title="Add Project", icon="plus", style={"marginBottom": 6}) + "</nav>"
            + attention_island(b, None) + "</div>")
    return window(b, b.xi("TopBar", side_panel=False), side + empty, b.xi("StatusBar", right="No sessions"))


@board("Quit-Dialog.dc.html", "8.4 Quit with live runs", "rest")
def _quit(b):
    dialog = b.xi("Dialog", title="3 sessions still running",
                  message="Quitting stops the shells and agents in them and everything they started. An agent conversation can be continued later with the CLI's resume.",
                  buttons=[{"label": "Stop and Quit", "prominent": True}, "Cancel"])
    overlay = f'<div style="position: absolute; left: 590px; top: 250px">{dialog}</div>'
    body = (sidebar(b) + workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"), terminal(b, TALKING))
            + side_panel(b, 0, tree(b)))
    return window(b, top_bar(b), body, status_bar(b, right="3 sessions running"), inactive=True, overlay=overlay)


@board("Store-Problem.dc.html", "8.5 A store problem in the sidebar", "rest")
def _store(b):
    problem = b.xi("Banner", "The disk is full. AIDesk keeps the sessions in memory and writes them again when it can. Free some space; nothing is lost while the app runs.",
                   kind="error", title="The saved sessions could not be written")
    body = (sidebar(b, problem=problem) + workspace(b, pane_header(b, "Claude Code · Checkout totals", folder=FOLDER, state="working", state_text="working · 3m 12s"), terminal(b, TALKING))
            + side_panel(b, 0, tree(b)))
    return window(b, top_bar(b), body, status_bar(b))


# ---------- writing ----------

GROUPS = [
    ("window", "1 · Window"), ("popups", "2 · Popups"), ("attention", "3 · Attention"), ("history", "4 · History and resume"),
    ("files", "5 · Files and editor"), ("git", "6 · Git and worktrees"), ("timeline", "7 · Timeline"), ("rest", "8 · Settings, appearance, first launch, Quit, problems"),
]


def page(title, markup, vals, w, h):
    data = json.dumps(vals, ensure_ascii=False, separators=(",", ":"))
    props = json.dumps({"theme": {"editor": "enum", "options": ["light", "dark"], "default": "light"},
                        "$preview": {"width": w, "height": h}}, separators=(",", ":"))
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{esc(title)}</title>
<script src="./support.js"></script>
<link rel="stylesheet" href="ds/aidesk/tokens.css">
<link rel="stylesheet" href="ds/aidesk/components/bundle.css">
<script src="ds/aidesk/components/bundle.js"></script>
</head>
<body>
<x-dc>
<helmet>
<style>body{{margin:0}}a{{color:var(--text-link)}}a:hover{{color:var(--text-link)}}</style>
</helmet>
{markup}
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{props}'>
const VALUES = {data};
class Component extends DCLogic {{
renderVals() {{
return Object.assign({{ theme: this.props.theme ?? 'light', yes: true, no: false }}, VALUES);
}}
}}
</script>
</body>
</html>
"""




def main():
    canvas_path = ROOT / "canvas.json"
    canvas = json.loads(canvas_path.read_text(encoding="utf-8"))
    for name in [k for k, v in canvas["boards"].items() if v.get("page") == "screens"]:
        del canvas["boards"][name]
    canvas["order"] = [n for n in canvas["order"] if n in canvas["boards"]]
    canvas["notes"] = {k: v for k, v in canvas["notes"].items() if v.get("page") != "screens"}
    pages = [p for p in canvas["pages"] if p["id"] != "screens"]
    canvas["pages"] = [{"id": "screens", "name": "Screens"}] + pages
    canvas["launch"] = {"view": "canvas", "page": "screens"}
    y = 0
    for group, label in GROUPS:
        members = [bd for bd in BOARDS if bd["group"] == group]
        x = 0
        canvas["notes"][f"group-{group}"] = {"x": 0, "y": y - 260, "text": label, "kind": "title1",
                                             "maxW": max(1440, sum(m["w"] + 80 for m in members) - 80), "page": "screens"}
        for bd in members:
            b = Board()
            markup = bd["fn"](b)
            vals = {k: v for k, v in b.vals.items() if v is not None}
            (ROOT / bd["file"]).write_text(page(bd["title"], markup, vals, bd["w"], bd["h"]), encoding="utf-8")
            canvas["boards"][bd["file"]] = {"x": x, "y": y, "w": bd["w"], "h": bd["h"], "title": bd["title"], "page": "screens"}
            canvas["order"].append(bd["file"])
            x += bd["w"] + 80
        y += max(m["h"] for m in members) + 120 + 260
    main_first = ["Main.dc.html"] + [n for n in canvas["order"] if n != "Main.dc.html"]
    canvas["order"] = main_first
    canvas_path.write_text(json.dumps(canvas, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"{len(BOARDS)} boards written; {datetime.date.today()}")


if __name__ == "__main__":
    main()
