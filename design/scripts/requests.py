#!/usr/bin/env python3
"""Writes the boards of phase 16 (the beta days' larger requests) into
design/prototype/ and their entries into design/prototype/canvas.json, on the
page "Requests · phase 16". The other pages are kept.

Groups:
  F9 / F17 The order of projects and of tabs (one design, drag and keyboard).
  F10      Hide Until… (the user's times of 2026-10-30).
  F11      The app icon (directions A, B, C, D; the user chooses).
  F12      Usage in the lower half of the side panel (layouts A to F and the
           states, with the choices for "nothing reported yet"; the user chooses).

The boards reuse the prototype's and the proposals' parts; what the system does
not have yet is drawn with its tokens, in each board's helmet (`rq-`). Icon
colours are read from tokens.json. The data are invented fixtures. Fixture
"now": Friday 30 October 2026, 14:21.

Usage: python3 design/scripts/requests.py   (Python 3.9, standard library only)
"""

import importlib.util
import json
import re
import pathlib

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("proposals", HERE / "proposals.py")
X = importlib.util.module_from_spec(spec)
spec.loader.exec_module(X)
P = X.P

ROOT = P.ROOT
W, H = P.W, P.H
esc = P.esc
PAGE = "requests"

TOKENS = {t["name"]: t["value"] for t in
          json.loads((ROOT.parent / "system" / "tokens.json").read_text(encoding="utf-8"))["color"]["tokens"]}


def col(name, theme="light"):
    return TOKENS[name][theme]


CSS = X.CSS + """
.rq-drop{position:relative;height:2px;margin:-1px 8px;background:var(--accent);border-radius:1px;z-index:1}
.rq-drop::before{content:"";position:absolute;left:-3px;top:-2px;width:6px;height:6px;border-radius:50%;background:var(--accent)}
.rq-ghost{opacity:.35}
.rq-lift{position:absolute;background:var(--popup-background);border:1px solid var(--popup-border);border-radius:var(--row-selection-radius);box-shadow:var(--shadow-popup);z-index:5}
.rq-lift .ad-row{width:100%;margin:0}
.rq-no{position:absolute;right:6px;top:6px;width:16px;height:16px;border-radius:50%;background:var(--status-error);color:var(--text-on-accent);display:flex;align-items:center;justify-content:center;font-size:11px;font-weight:600}
.rq-caption{font-size:11px;line-height:14px;font-weight:600;color:var(--text-muted);margin:0 0 8px}
.rq-solo{display:flex;flex-direction:column;width:var(--sidebar-width);height:330px}
.rq-solo .ad-island{flex:1;min-height:0;overflow:hidden}
.rq-tabgap{flex:none;height:28px;width:150px;margin-right:var(--tab-spacing);border-radius:var(--tab-radius);background:var(--selection-active)}
.rq-lifttab{position:absolute;z-index:5;border-radius:var(--tab-radius);box-shadow:var(--shadow-popup);background:var(--tab-selected-background)}
.rq-sheet{width:380px;padding:20px;border-radius:12px;background:var(--n-menu);box-shadow:var(--shadow-popup),0 0 0 .5px var(--n-border);color:var(--n-text);display:flex;flex-direction:column;gap:12px}
.rq-sheet h3{margin:0;font-size:13px;line-height:16px;font-weight:700}
.rq-sheet p{margin:0;font-size:11px;line-height:14px}
.rq-sheet-row{display:flex;align-items:center;gap:8px}
.rq-sheet-row label{width:44px;text-align:right}
.rq-stepper{height:22px;padding:0 8px;border-radius:5px;background:var(--n-field);box-shadow:0 0 0 .5px var(--n-border);display:inline-flex;align-items:center;font-variant-numeric:tabular-nums}
.rq-sheet-end{display:flex;justify-content:flex-end;gap:8px}
.rq-num{font-variant-numeric:tabular-nums}
.rq-mark{font-family:var(--font-mono);font-size:13px;line-height:16px;width:14px;text-align:center;flex:none}
.rq-usage{flex:1;min-height:0;overflow:hidden;display:flex;flex-direction:column}
.rq-usage.is-short{flex:none}
.rq-usage-head{display:flex;align-items:center;gap:6px;height:30px;padding:0 12px;font-weight:600;border-bottom:1px solid var(--separator);flex:none}
.rq-provider{padding:8px 12px 10px;display:flex;flex-direction:column;gap:7px}
.rq-provider+.rq-provider{border-top:1px solid var(--separator)}
.rq-provider-name{display:flex;align-items:center;gap:6px;font-weight:600}
.rq-meter{display:flex;flex-direction:column;gap:3px}
.rq-meter-head{display:flex;justify-content:space-between;font-size:12px;line-height:14px}
.rq-meter-head b{font-weight:600}
.rq-track{height:5px;border-radius:3px;background:var(--inset-background);box-shadow:inset 0 0 0 .5px var(--separator);overflow:hidden}
.rq-fill{display:block;height:100%;border-radius:3px}
.rq-small{font-size:11px;line-height:14px;color:var(--text-secondary)}
.rq-source{font-size:11px;line-height:14px;color:var(--text-secondary);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.rq-table{display:grid;grid-template-columns:1fr 54px 54px;column-gap:8px;padding:6px 12px 8px;align-items:start}
.rq-table>.rq-th{font-size:11px;line-height:14px;font-weight:600;color:var(--text-muted);padding-bottom:4px}
.rq-table>.rq-sep{grid-column:1/-1;height:1px;background:var(--separator);margin:6px 0}
.rq-cell{display:flex;flex-direction:column;gap:2px}
.rq-rings{display:flex;gap:8px}
.rq-ring{flex:1;display:flex;flex-direction:column;align-items:center;gap:2px;text-align:center}
.rq-pname{display:flex;align-items:center;gap:6px;font-weight:600;padding:8px 12px 0}
.rq-figs{display:flex;flex-direction:column;gap:6px;padding:6px 8px 0}
.rq-figs.is-row{flex-direction:row}
.rq-fig{flex:1;min-width:0;box-sizing:border-box;padding:7px 8px 8px;border-radius:var(--row-selection-radius);background:var(--inset-background);display:flex;flex-direction:column;gap:5px}
.rq-fig-head{display:flex;align-items:center;justify-content:space-between;gap:6px}
.rq-fig-value{font-size:20px;line-height:24px;font-weight:600;font-variant-numeric:tabular-nums}
.rq-pill{font-size:11px;line-height:14px;padding:1px 6px;border-radius:8px;background:var(--island-background);color:var(--text-secondary);white-space:nowrap}
.rq-fig .rq-track{height:var(--usage-bar-height);background:var(--island-background);box-shadow:none}
.rq-fig-label{font-size:11px;line-height:14px;color:var(--text-secondary);white-space:nowrap}
.rq-foot{margin-top:auto;padding:7px 12px 8px;display:flex;align-items:center;gap:6px;min-width:0}
.rq-seghead{padding:7px 8px 1px}
.rq-fig-none{color:var(--text-secondary)}
.rq-fold{display:inline-flex;align-items:center;gap:4px;font-weight:400}
.rq-tip{position:absolute;left:24px;top:96px;width:214px;z-index:5;padding:8px 10px;border-radius:8px;background:var(--popup-background);border:1px solid var(--popup-border);box-shadow:var(--shadow-popup);display:flex;flex-direction:column;gap:2px;font-size:12px;line-height:15px}
.rq-scroll{position:absolute;right:2px;top:32px;width:4px;height:60px;border-radius:2px;background:var(--text-disabled)}
.rq-empty{font-size:11px;line-height:14px;color:var(--text-secondary)}
.rq-half{position:absolute;top:0;bottom:0;width:720px;background:var(--window-background);color:var(--text-primary);box-sizing:border-box;padding:20px 24px;display:flex;flex-direction:column;gap:18px}
.rq-sizes{display:flex;align-items:flex-end;gap:16px}
.rq-size{display:flex;flex-direction:column;align-items:center;gap:6px;font-size:11px;line-height:14px;color:var(--text-secondary)}
.rq-dock{align-self:center;display:flex;align-items:flex-end;gap:8px;padding:6px 10px;border-radius:18px;background:var(--n-menu);box-shadow:0 0 0 .5px var(--n-border),var(--shadow-popup)}
.rq-other{width:64px;height:64px;box-sizing:border-box;padding:6px}
.rq-other span{display:block;width:100%;height:100%;border-radius:12px;background:var(--n-off)}
.rq-finder{display:flex;gap:12px}
.rq-pane{flex:1;background:var(--island-background);border-radius:var(--island-radius);padding:8px;min-width:0}
.rq-frow{display:flex;align-items:center;gap:6px;height:22px;padding:0 6px;border-radius:4px;font-size:13px;white-space:nowrap}
.rq-frow.is-on{background:var(--selection-active)}
.rq-frow em{margin-left:auto;font-style:normal;font-size:11px;color:var(--text-secondary)}
.rq-fgrid{display:flex;gap:24px;padding:10px 12px}
.rq-fitem{display:flex;flex-direction:column;align-items:center;gap:4px;font-size:12px;width:76px}
.rq-sw{width:64px;height:64px;box-sizing:border-box;padding:6px}
.rq-sw span{display:block;width:100%;height:100%;border-radius:12px;background:var(--n-off)}
.rq-grid{position:absolute;inset:0;display:grid;grid-template-columns:repeat(4,1fr);grid-auto-rows:1fr}
.rq-gcell{display:flex;flex-direction:column;align-items:center;justify-content:center;gap:10px;background:var(--window-background);color:var(--text-primary);padding:12px;text-align:center}
.rq-gcell b{font-weight:600;font-size:13px}
.rq-card{width:260px;flex:none;display:flex;flex-direction:column;gap:6px}
.rq-card .ad-island{display:block;overflow:hidden}
.rq-cards{display:flex;gap:14px;padding:14px 16px;background:var(--window-background);color:var(--text-primary);align-items:flex-start}
"""


# ---------- the projects island drawn by hand, for what the component cannot show ----------

def lead(b, color, pinned=False):
    return f'<span class="ad-row-tree">{X.ico(b, "pin.fill" if pinned else "folder", 14, f"var(--px-{color})")}</span>'


def row(b, name, detail, color="c6", pinned=False, selected=False, inactive=False, hover=False, trail=""):
    return X.raw_row(name, detail, lead=lead(b, color, pinned), selected=selected, inactive=inactive, hover=hover, trail=trail)


def badge(b, count, kind="warning"):
    return f'<span style="margin-left: auto; display: flex">{b.xi("AttentionBadge", count=count, kind=kind)}</span>'


def left_column(b, rows_html, attention="standard", items=None):
    if items is None:
        items = P.ATTENTION.get(attention or "", [])
    return ('<div class="ad-column" style="width: var(--sidebar-width); flex: none">'
            '<div class="ad-island ad-projects" aria-label="Projects" style="flex: 1; min-height: 0; display: flex; flex-direction: column">'
            + b.xi("SearchButton") + f'<div class="ad-island-scroll">{rows_html}</div>'
            + '<div class="ad-island-footer">' + b.xi("ListRow", icon="folder.badge.plus", title="Add Project…") + "</div></div>"
            + P.slot(b, "AttentionIsland", style="flex: none; display: flex; flex-direction: column", items=items)
            + "</div>")


def centre(b, tab_list=None, tabs_html=None):
    header = P.pane_header(b, "Claude Code · Checkout totals", folder=P.FOLDER, state="working", state_text="working · 3m 12s")
    head = b.xi("TabRow", tabs_html, count=24, scroll_back=True) if tabs_html is not None else P.tab_row(b, tab_list)
    return f'<section class="ad-island" aria-label="Workspace" style="flex: 1">{head}{header}{P.terminal(b, P.TALKING)}</section>'


def full_window(b, left, centre_html=None, right=None, overlay="", top_props=None):
    top = P.top_bar(b, **(top_props or {}))
    return P.window(b, top, left + (centre_html or centre(b)) + (right or P.side_panel(b, 0, P.tree(b))), P.status_bar(b), overlay=overlay)


TABS = [dict(t, closable=True) for t in P.STANDARD_TABS]


def tab(b, index, **extra):
    return b.xi("Tab", **dict(TABS[index], **extra))


BOARDS = []


def board(file, title, group, note, w=W, h=H):
    def wrap(fn):
        BOARDS.append(dict(file=file, title=title, group=group, note=note, w=w, h=h, fn=fn))
        return fn
    return wrap


# ---------- F9 / F17 ----------

SECTIONS_NOTE = ("F9 Projects by drag and drop\n\n"
                 "• Drag a row: it lifts under the pointer, its place dims, an accent line shows where it lands; the list scrolls at its edges. Drop saves at once (the order survives a restart).\n"
                 "• A project moves only within its own section: Pinned, a group, or the rest. Pin / group are still set from the menu.\n"
                 "• Worktree rows follow their project and are not dragged. Hidden projects keep their place for when they come back.\n"
                 "• Dragging starts after 4 pt of movement, so a click still selects.")


@board("Request-Project-Drag.dc.html", "F9.1 Dragging a project · the drop line", "order", SECTIONS_NOTE)
def _project_drag(b):
    rows = (b.xi("SectionHeader", "Pinned")
            + row(b, "lumen-shop", "6 sessions · 3 running", "c6", pinned=True, selected=True)
            + row(b, "harbor-api", "4 sessions · 1 running", "c4", pinned=True)
            + b.xi("SectionHeader", "Clients")
            + row(b, "quill-cms", "3 sessions · 1 running", "c7")
            + row(b, "atlas-billing", "no sessions", "c2")
            + b.xi("SectionHeader", "Projects")
            + '<div class="rq-ghost">' + row(b, "orbit-docs", "2 sessions · 1 finished", "c5") + "</div>"
            + row(b, "sandbox", "1 session", "c8")
            + '<div class="rq-drop"></div>'
            + row(b, "mercury-mail", "2 sessions", "c1")
            + row(b, "tide-tools", "no sessions", "c3"))
    lift = ('<div class="rq-lift" style="left: 40px; top: 418px; width: 226px">' + row(b, "orbit-docs", "2 sessions · 1 finished", "c5") + "</div>")
    return full_window(b, left_column(b, rows), overlay=lift)


def solo(b, caption, rows, overlay=""):
    return (f'<div style="position: relative"><p class="rq-caption">{esc(caption)}</p><div class="rq-solo"><div class="ad-island ad-projects">'
            + f'<div class="ad-island-scroll">{rows}</div></div></div>{overlay}</div>')


@board("Request-Project-Rules.dc.html", "F9.2 Within a section · refused across · Move Up / Move Down", "order",
       "F9.2 The rules and the keyboard\n\n"
       "• Within Pinned; within a group: the drop line, as the rest.\n"
       "• Out of its section: no line, the row shows a refused sign, a drop puts it back where it was. No question.\n"
       "• The keyboard alternative: the project's menu has Move Up / Move Down (also the Project menu of the menu bar, ⇧⌥⌘↑ / ⇧⌥⌘↓); off at the ends of its section. ⌥⌘↑ / ↓ still switch projects.\n"
       "• VoiceOver: the same two actions on the row.", h=500)
def _project_rules(b):
    pinned = (b.xi("SectionHeader", "Pinned") + row(b, "lumen-shop", "6 sessions · 3 running", "c6", pinned=True, selected=True)
              + '<div class="rq-drop"></div>' + row(b, "harbor-api", "4 sessions · 1 running", "c4", pinned=True)
              + '<div class="rq-ghost">' + row(b, "pier-ops", "1 session", "c5", pinned=True) + "</div>")
    group = (b.xi("SectionHeader", "Clients") + row(b, "quill-cms", "3 sessions · 1 running", "c7")
             + '<div class="rq-ghost">' + row(b, "atlas-billing", "no sessions", "c2") + "</div>"
             + '<div class="rq-drop"></div>' + row(b, "brook-admin", "2 sessions", "c1"))
    refused = (b.xi("SectionHeader", "Pinned") + row(b, "lumen-shop", "6 sessions · 3 running", "c6", pinned=True)
               + b.xi("SectionHeader", "Projects") + '<div class="rq-ghost">' + row(b, "orbit-docs", "2 sessions · 1 finished", "c5") + "</div>"
               + row(b, "sandbox", "1 session", "c8"))
    lift = ('<div class="rq-lift" style="left: 14px; top: 64px; width: 226px">' + row(b, "orbit-docs", "2 sessions · 1 finished", "c5")
            + '<span class="rq-no" aria-label="Refused">×</span></div>')
    menu_rows = (b.xi("SectionHeader", "Projects") + row(b, "orbit-docs", "2 sessions · 1 finished", "c5", hover=True) + row(b, "sandbox", "1 session", "c8"))
    menu = X.popup(X.pop_item(b, "Move Up", kbd="⇧⌥⌘↑", muted=True) + X.pop_item(b, "Move Down", kbd="⇧⌥⌘↓", hover=True) + '<div class="px-sep"></div>'
                   + X.pop_item(b, "Pin Project") + X.pop_item(b, "Hide Project") + X.pop_item(b, "Hide Until…", chev=True), 60, 72, 210)
    return (f'<div data-theme="{{{{theme}}}}" class="ad-root" style="position: relative; width: {W}px; height: 500px; background: var(--window-background); color: var(--text-primary); '
            'display: flex; gap: 24px; padding: 24px; box-sizing: border-box">'
            + solo(b, "Within Pinned", pinned) + solo(b, "Within a group", group) + solo(b, "Across sections: refused", refused, lift)
            + solo(b, "The keyboard and the menu", menu_rows, menu) + "</div>")


@board("Request-Tab-Drag.dc.html", "F17.1 Dragging a tab · its gap", "order",
       "F17 Tabs left and right\n\n"
       "• Drag a tab: it lifts under the pointer and the others open a gap where it lands (they slide in at most 150 ms; with Reduce Motion they jump). Drop saves the order for the project; it survives a restart.\n"
       "• At the row's edges the tabs scroll, as the arrows do. The \"+\" stays after the last tab.\n"
       "• Dragging never switches, stops or restarts a session. A click still selects; × still closes.\n"
       "• \"All N\" lists keep their own sort (last activity).")
def _tab_drag(b):
    tabs = (tab(b, 0) + tab(b, 2) + '<div class="rq-tabgap" aria-hidden="true"></div>' + tab(b, 3) + tab(b, 4) + tab(b, 5))
    lift = f'<div class="rq-lifttab" style="left: 660px; top: 54px">{tab(b, 1)}</div>'
    return full_window(b, P.sidebar(b), centre(b, tabs_html=tabs), overlay=lift)


@board("Request-Tab-Menu.dc.html", "F17.2 Move Tab Left / Right · the tab's menu and the keyboard", "order",
       "F17.2 The keyboard alternative\n\n"
       "• The tab's menu and the Window menu of the menu bar have Move Tab Left and Move Tab Right (⇧⌥⌘[ and ⇧⌥⌘]); off at the row's ends.\n"
       "• The moved tab stays selected and in view.\n"
       "• In a split, the second pane's tab moves the same way and keeps its mark.")
def _tab_menu(b):
    menu = X.popup(X.pop_item(b, "Rename…") + X.pop_item(b, "Mark as Unread") + '<div class="px-sep"></div>'
                   + X.pop_item(b, "Move Tab Left", kbd="⇧⌥⌘[", hover=True) + X.pop_item(b, "Move Tab Right", kbd="⇧⌥⌘]") + '<div class="px-sep"></div>'
                   + X.pop_item(b, "Close Session", kbd="⌘W"), 470, 84, 240)
    return full_window(b, P.sidebar(b), centre(b, tab_list=[dict(t, hover=t["title"] == "Fix flaky invoice test") for t in TABS]), overlay=menu)


# ---------- F10 ----------

HIDE_COMMON = ("\n\nThe user's decision (2026-10-30): the times as in Slack. A hidden project's waiting agent reaches the user as usual; only its row is hidden and its sessions keep running.")


def hidden_group(b, rows, count, attention=0):
    head = (f'<div class="ad-section">{X.ico(b, "chevron.down", 10)}<span>Hidden</span>'
            f'<span class="ad-num" style="font-weight: 400">{count}</span>'
            + (f'<span style="margin-left: auto; display: flex">{b.xi("AttentionBadge", count=attention, kind="warning")}</span>' if attention else "") + "</div>")
    return head + rows


@board("Request-Hide-Menu.dc.html", "F10.1 Hide Until… in the project's menu", "hide",
       "F10.1 The project's menu\n\n"
       "• Hide Until ▸ 30 Minutes, 1 Hour, 3 Hours, Tomorrow 9:00, Monday 9:00, Custom…; each says the moment it means, so \"Tomorrow\" needs no thought.\n"
       "• Next to it stays Hide Project: hidden with no time, until Unhide, as today.\n"
       "• \"Monday\" on a Monday is the next Monday. The time is the Mac's wall clock." + HIDE_COMMON)
def _hide_menu(b):
    rows = (b.xi("SectionHeader", "Pinned") + row(b, "lumen-shop", "6 sessions · 3 running", "c6", pinned=True, selected=True)
            + row(b, "harbor-api", "4 sessions · 1 running", "c4", pinned=True)
            + b.xi("SectionHeader", "Projects") + row(b, "orbit-docs", "2 sessions · 1 finished", "c5", hover=True)
            + row(b, "sandbox", "1 session", "c8"))
    menu = X.popup(X.pop_item(b, "New Session", chev=True) + '<div class="px-sep"></div>' + X.pop_item(b, "Move Up") + X.pop_item(b, "Move Down") + '<div class="px-sep"></div>'
                   + X.pop_item(b, "Colour", chev=True) + X.pop_item(b, "Pin Project") + '<div class="px-sep"></div>'
                   + X.pop_item(b, "Hide Project") + X.pop_item(b, "Hide Until…", chev=True, hover=True), 190, 210, 200)
    sub = X.popup(X.pop_item(b, "30 Minutes", end="14:51") + X.pop_item(b, "1 Hour", end="15:21", hover=True) + X.pop_item(b, "3 Hours", end="17:21")
                  + '<div class="px-sep"></div>' + X.pop_item(b, "Tomorrow 9:00", end="Sat 31 Oct") + X.pop_item(b, "Monday 9:00", end="Mon 2 Nov")
                  + '<div class="px-sep"></div>' + X.pop_item(b, "Custom…"), 392, 362, 220)
    return full_window(b, left_column(b, rows), overlay=menu + sub)


@board("Request-Hide-Custom.dc.html", "F10.2 Custom… a date and a time · a hidden row's menu", "hide",
       "F10.2 Custom and changing the time\n\n"
       "• Custom… is a native sheet with the date and time pickers, today + 1 day by default at 9:00. A moment in the past keeps Hide off and says why.\n"
       "• A hidden row's menu: Show Now, Hide Until ▸ the same times (with the current one checked), Hide Project keeps it hidden with no time.\n"
       "• The moment is shown in the system zone; a change of zone keeps the absolute moment." + HIDE_COMMON)
def _hide_custom(b):
    rows = (b.xi("SectionHeader", "Pinned") + row(b, "lumen-shop", "6 sessions · 3 running", "c6", pinned=True, selected=True)
            + b.xi("SectionHeader", "Projects") + row(b, "sandbox", "1 session", "c8")
            + hidden_group(b, row(b, "quill-cms", "until 17:21 · 1 running", "c7", hover=True), 1))
    menu = X.popup(X.pop_item(b, "Show Now", hover=True) + X.pop_item(b, "Hide Until…", chev=True) + X.pop_item(b, "Hide Project"), 190, 214, 170)
    sheet = ('<div class="ad-native rq-sheet" role="dialog" aria-label="Hide orbit-docs until" style="position: absolute; left: 530px; top: 60px">'
             "<h3>Hide “orbit-docs” until</h3><p>Its row comes back at this moment. Its sessions keep running, and a waiting agent still reaches you.</p>"
             '<div class="rq-sheet-row"><label for="d">Date</label><span id="d" class="rq-stepper">31.10.2026</span></div>'
             '<div class="rq-sheet-row"><label for="t">Time</label><span id="t" class="rq-stepper">09:00</span><span class="rq-small">GMT+3</span></div>'
             '<div class="rq-sheet-end">' + b.xi("Button", "Cancel") + b.xi("Button", "Hide", prominent=True) + "</div></div>")
    return full_window(b, left_column(b, rows), overlay=menu + sheet)


@board("Request-Hide-Group.dc.html", "F10.3 Hidden until · a waiting agent still reaches you", "hide",
       "F10.3 Where a hidden project is\n\n"
       "• It moves to the folded Hidden group at the end of the list, as Hide Project does today; its second line says until when (the exact moment in its tooltip).\n"
       "• Its agents work on. A waiting one: the Attention island, the top bar's banner, the macOS notification, the Dock counter and ⇧⌘U as for any project; the Hidden group carries the count while folded. Opening it shows the session; the project stays hidden until its time.\n"
       "• At its time the row goes back to its place in its section, with nothing else changed, no notification. Checked at launch, after sleep and by one timer that sleeps until the nearest return: no polling.\n"
       "• A return missed while the Mac slept or the app was closed happens at once on the next wake or launch." + HIDE_COMMON)
def _hide_group(b):
    rows = (b.xi("SectionHeader", "Pinned") + row(b, "lumen-shop", "6 sessions · 3 running", "c6", pinned=True, selected=True)
            + row(b, "harbor-api", "4 sessions · 1 running", "c4", pinned=True)
            + b.xi("SectionHeader", "Projects") + row(b, "sandbox", "1 session", "c8") + row(b, "mercury-mail", "2 sessions", "c1")
            + hidden_group(b, row(b, "orbit-docs", "until 15:21 · 1 waiting", "c5", trail=badge(b, 1))
                           + row(b, "quill-cms", "until tomorrow 9:00 · 1 running", "c7")
                           + row(b, "tide-tools", "hidden · no time", "c3"), 3, 1))
    items = [{"title": "Docs search", "project": "orbit-docs", "state": "waiting", "reason": "needs permission", "time": "14:40"},
             {"title": "Fix flaky invoice test", "project": "lumen-shop", "worktree": "fix-cart", "state": "finished", "time": "14:02"}]
    return full_window(b, left_column(b, rows, items=items),
                       top_props=dict(attention={"kind": "warning", "text": "Claude Code in orbit-docs is waiting for permission"}))


# ---------- F11 ----------

def icon_art(direction, small):
    """The icon's drawing inside the 1024 grid (the body is 824 wide, as macOS's icon grid)."""
    if direction == "A":
        ground, isl, dot = col("accent"), col("island-background"), col("status-warning")
        if small:
            return (f'<rect x="190" y="200" width="200" height="624" rx="56" fill="{isl}"/>'
                    f'<rect x="430" y="200" width="404" height="624" rx="56" fill="{isl}"/>'), ground
        return (f'<rect x="190" y="210" width="178" height="340" rx="40" fill="{isl}"/>'
                f'<rect x="190" y="574" width="178" height="240" rx="40" fill="{isl}"/>'
                f'<circle cx="279" cy="694" r="42" fill="{dot}"/>'
                f'<rect x="392" y="210" width="280" height="604" rx="40" fill="{isl}"/>'
                f'<path d="M450 420l70 60-70 60" fill="none" stroke="{ground}" stroke-width="40" stroke-linecap="round" stroke-linejoin="round"/>'
                f'<rect x="696" y="210" width="138" height="604" rx="40" fill="{isl}"/>'), ground
    if direction == "B":
        ground, ink, cursor, dot = col("island-background", "dark"), col("text-primary", "dark"), col("status-brand", "dark"), col("status-warning", "dark")
        stroke, r = (120, 104) if small else (84, 70)
        return (f'<path d="M292 356l196 156-196 156" fill="none" stroke="{ink}" stroke-width="{stroke}" stroke-linecap="round" stroke-linejoin="round"/>'
                f'<rect x="540" y="{612 if small else 620}" width="208" height="{100 if small else 70}" rx="{24 if small else 16}" fill="{cursor}"/>'
                f'<circle cx="736" cy="296" r="{r}" fill="{dot}"/>'), ground
    if direction == "C":
        ground = col("island-background")
        colours = [col("status-brand"), col("status-warning"), col("status-success")]
        bar, line = col("inset-background"), col("window-background")
        out = ""
        if small:
            for i, c in enumerate(colours):
                y = 204 + i * 216
                out += f'<rect x="184" y="{y}" width="656" height="184" rx="60" fill="{col("window-background")}"/><circle cx="288" cy="{y + 92}" r="62" fill="{c}"/>'
            return out, ground
        for i, c in enumerate(colours):
            y = 232 + i * 196
            selected = i == 1
            fill = col("accent") if selected else bar
            text = col("island-background") if selected else col("text-muted")
            out += (f'<rect x="196" y="{y}" width="632" height="156" rx="52" fill="{fill}" stroke="{line}" stroke-width="{0 if selected else 6}"/>'
                    f'<circle cx="282" cy="{y + 78}" r="38" fill="{col("island-background") if selected else c}"/>'
                    f'<rect x="352" y="{y + 60}" width="{360 - i * 60}" height="36" rx="18" fill="{text}"/>')
        return out, ground
    ground, ink, cursor = col("accent", "dark"), col("island-background"), col("status-warning", "dark")
    stroke = 138 if small else 104
    return (f'<path d="M512 242L290 782M512 242l222 540" fill="none" stroke="{ink}" stroke-width="{stroke}" stroke-linecap="round" stroke-linejoin="round"/>'
            f'<rect x="{392 if small else 408}" y="{554 if small else 574}" width="{240 if small else 208}" height="{96 if small else 76}" rx="16" fill="{cursor}"/>'), ground


def icon(direction, size):
    art, ground = icon_art(direction, size <= 32)
    border = f'<rect x="100.5" y="100.5" width="823" height="823" rx="185" fill="none" stroke="{col("window-background")}" stroke-width="6"/>' if direction == "C" else ""
    return (f'<svg width="{size}" height="{size}" viewBox="0 0 1024 1024" role="img" aria-label="AIDesk icon, direction {direction}" style="display: block; flex: none; filter: drop-shadow(0 {max(size // 64, 1)}px {max(size // 32, 1)}px rgba(0,0,0,.28))">'
            f'<rect x="100" y="100" width="824" height="824" rx="185" fill="{ground}"/>{art}{border}</svg>')


def icon_half(direction, theme, left):
    sizes = "".join(f'<span class="rq-size">{icon(direction, s)}<span>{s}</span></span>' for s in (200, 128, 64, 48, 32, 16))
    other = '<span class="rq-other"><span></span></span>'
    dock = f'<div class="rq-dock" aria-label="Dock">{other}{other}{icon(direction, 64)}{other}{other}</div>'
    finder = ('<div class="rq-finder"><div class="rq-pane">'
              f'<div class="rq-frow is-on">{icon(direction, 16)}<span>AIDesk.app</span><em>30 Oct 2026, 14:02</em></div>'
              '<div class="rq-frow"><span class="rq-sw" style="width:16px;height:16px;padding:0;display:inline-block"><span style="border-radius:3px"></span></span><span>Another.app</span><em>12 Oct 2026, 09:41</em></div>'
              '<div class="rq-frow"><span class="rq-sw" style="width:16px;height:16px;padding:0;display:inline-block"><span style="border-radius:3px"></span></span><span>Utilities</span><em>2 Sep 2026, 18:10</em></div>'
              '</div><div class="rq-pane"><div class="rq-fgrid">'
              f'<span class="rq-fitem">{icon(direction, 64)}<span>AIDesk</span></span>'
              '<span class="rq-fitem"><span class="rq-sw"><span></span></span><span>Another</span></span></div></div></div>')
    return (f'<div class="rq-half ad-root ad-native" data-theme="{theme}" style="left: {left}px">'
            f'<div class="rq-sizes">{sizes}</div>{dock}{finder}</div>')


ICONS = {
    "A": ("Islands", "The app's own layout: islands on a blue frame, with one amber dot for the session that waits. At 32 pt and below it is two blocks. Says \"this window\"; it is the most specific to AIDesk."),
    "B": ("Prompt and dot", "A terminal prompt and cursor on the dark island colour, with the amber dot of a waiting agent. Reads as a terminal tool at once and stays clear at 16 pt. Recommended: it says the app's two ideas, terminals and who waits."),
    "C": ("Session tabs", "Three stacked session tabs with their state dots: working, waiting (selected), finished. The only light icon; the most colour. At 32 pt and below the bars and dots only."),
    "D": ("A with a cursor", "A monogram: the letter A whose crossbar is an amber cursor, on blue. The most logo-like and the least descriptive; it does not say what the app does."),
}

for key, (name, words) in ICONS.items():
    def _make(direction):
        def _icon_board(b):
            return f'<div style="position: relative; width: {W}px; height: 500px; overflow: hidden">{icon_half(direction, "light", 0)}{icon_half(direction, "dark", 720)}</div>'
        return _icon_board
    board(f"Request-Icon-{key}.dc.html", f"F11.{key} {name}", "icon",
          f"F11.{key} {name}\n\n{words}\n\nDrawn in the 1024 grid of a macOS icon. 200, 128, 64, 48, 32 and 16 pt; the Dock and Finder's list and icon views, light and dark. "
          "The grey shapes stand for other apps. One icon for both appearances: macOS 15 has no separate dark app icon.", h=500)(_make(key))


@board("Request-Icon-Compare.dc.html", "F11 The four directions side by side", "icon",
       "F11 Choose one direction, or none\n\nA Islands · B Prompt and dot (chosen by the user, 2026-10-30) · C Session tabs · D A with a cursor. "
       "The top row is the Dock's 64 pt on light, the second on dark; the small pair is Finder's 32 and 16 pt. A choice may be changed: another colour, or part of one with part of another.",
       h=620)
def _icon_compare(b):
    cells = ""
    for theme in ("light", "dark"):
        for key, (name, _) in ICONS.items():
            cells += (f'<div class="rq-gcell ad-root" data-theme="{theme}">{icon(key, 96)}'
                      f'<div style="display: flex; align-items: center; gap: 10px">{icon(key, 32)}{icon(key, 16)}</div><b>{key} · {esc(name)}</b></div>')
    return f'<div style="position: relative; width: {W}px; height: 620px; overflow: hidden"><div class="rq-grid">{cells}</div></div>'


# ---------- F12 ----------

CLAUDE = dict(name="Claude Code", mark="✳", logo="claude.svg", color="var(--mark-2)", five=(42, "17:40", "in 3 h 18 min"), week=(18, "Mon 9:00", "in 2 days"),
              source="Reported 14:21:08 · Checkout totals")
CODEX = dict(name="Codex", mark="›", logo="codex.svg", color="var(--mark-5)", five=(12, "16:05", "in 1 h 43 min"), week=(30, "Thu 11:20", "in 5 days"),
             source="Reported 14:02:51 · Fix flaky invoice test")


def level(pct, dim=False):
    if dim:
        return "var(--text-disabled)"
    return "var(--status-error)" if pct >= 95 else "var(--status-warning)" if pct >= 80 else "var(--status-brand)"


def mark(p):
    return f'<span class="rq-mark" style="color: {p["color"]}" aria-hidden="true">{p["mark"]}</span>'


def meter(label, value, dim=False, note=None):
    pct, at, rel = value
    text = note or f"Resets {at} · {rel}"
    return (f'<div class="rq-meter" role="img" aria-label="{label}: {pct}% used. {esc(text)}"><div class="rq-meter-head"><span>{label}</span><b class="rq-num">{pct}%</b></div>'
            f'<div class="rq-track"><span class="rq-fill" style="width: {pct}%; background: {level(pct, dim)}"></span></div><span class="rq-small">{esc(text)}</span></div>')


def provider_card(p, dim=False, five_note=None, week_note=None, source=None):
    return (f'<div class="rq-provider"><div class="rq-provider-name">{mark(p)}{p["name"]}</div>'
            + meter("5 hours", p["five"], dim, five_note) + meter("Week", p["week"], dim, week_note)
            + f'<span class="rq-source" title="{esc(source or p["source"])}">{esc(source or p["source"])}</span></div>')


def usage_cards(short=False):
    return (f'<aside class="ad-island rq-usage{" is-short" if short else ""}" aria-label="Usage"><div class="rq-usage-head">Usage</div>'
            + provider_card(CLAUDE) + provider_card(CODEX) + "</aside>")


def cell(value):
    pct, at, _ = value
    return (f'<div class="rq-cell" role="img" aria-label="{pct}% used, resets {at}"><b class="rq-num" style="font-weight: 600">{pct}%</b>'
            f'<div class="rq-track"><span class="rq-fill" style="width: {pct}%; background: {level(pct)}"></span></div>'
            f'<span class="rq-small rq-num">{esc(at)}</span></div>')


def usage_table(short=True):
    body = '<div class="rq-table"><span class="rq-th"></span><span class="rq-th">5 hours</span><span class="rq-th">Week</span>'
    for i, p in enumerate((CLAUDE, CODEX)):
        if i:
            body += '<span class="rq-sep"></span>'
        body += (f'<div style="display: flex; flex-direction: column; gap: 2px; min-width: 0"><span class="rq-provider-name" style="white-space: nowrap">{mark(p)}{p["name"]}</span>'
                 f'<span class="rq-source" title="{esc(p["source"])}">{esc(p["source"].split(" · ")[0].replace("Reported ", ""))}</span></div>' + cell(p["five"]) + cell(p["week"]))
    return f'<aside class="ad-island rq-usage is-short" aria-label="Usage"><div class="rq-usage-head">Usage</div>{body}</div></aside>'


def ring(label, value):
    pct, at, _ = value
    r, stroke = 21, 5
    length = 2 * 3.14159 * r
    return (f'<div class="rq-ring" role="img" aria-label="{label}: {pct}% used, resets {at}"><svg width="56" height="56" viewBox="0 0 56 56" aria-hidden="true">'
            f'<circle cx="28" cy="28" r="{r}" fill="none" stroke="var(--inset-background)" stroke-width="{stroke}"/>'
            f'<circle cx="28" cy="28" r="{r}" fill="none" stroke="{level(pct)}" stroke-width="{stroke}" stroke-linecap="round" stroke-dasharray="{length * pct / 100:.1f} {length:.1f}" transform="rotate(-90 28 28)"/>'
            f'<text x="28" y="32" text-anchor="middle" font-size="12" font-weight="600" fill="var(--text-primary)">{pct}%</text></svg>'
            f'<span style="font-size: 12px; line-height: 14px">{label}</span><span class="rq-small rq-num">{esc(at)}</span></div>')


def usage_rings():
    body = ""
    for p in (CLAUDE, CODEX):
        body += (f'<div class="rq-provider"><div class="rq-provider-name">{mark(p)}{p["name"]}</div>'
                 f'<div class="rq-rings">{ring("5 hours", p["five"])}{ring("Week", p["week"])}</div>'
                 f'<span class="rq-source" title="{esc(p["source"])}">{esc(p["source"])}</span></div>')
    return f'<aside class="ad-island rq-usage" aria-label="Usage"><div class="rq-usage-head">Usage</div>{body}</aside>'


def fig_fill(p, pct, dim=False):
    """Blue until it matters, as the user decided: orange from 80%, red from 95%."""
    return level(pct, dim)


def fig_word(pct):
    return "limit" if pct >= 100 else "critical" if pct >= 95 else "high" if pct >= 80 else ""


def logo(p, size=16):
    """The agent's own colour logo, inline: design/system/brand/agents."""
    text = (ROOT.parent / "system" / "brand" / "agents" / p["logo"]).read_text(encoding="utf-8")
    text = re.sub(r"<title>.*?</title>", "", text)
    text = re.sub(r'height="1em" style="[^"]*"', f'height="{size}"', text, count=1).replace('width="1em"', f'width="{size}" aria-hidden="true" style="flex: none"', 1)
    return text


def figure(p, label, value):
    """One window as the example shows it: a large %, the window in a pill, a thick bar, the reset in words."""
    pct, at, rel = value
    word = fig_word(pct)
    pill = f"{label} · {word}" if word else label
    return (f'<div class="rq-fig" role="img" title="Resets {esc(at)}" aria-label="{label}: {pct}% used{", " + word if word else ""}. Resets {esc(at)}, {esc(rel)}">'
            f'<div class="rq-fig-head"><span class="rq-fig-value">{pct}%</span><span class="rq-pill">{pill}</span></div>'
            f'<div class="rq-track"><span class="rq-fill" style="width: {pct}%; background: {fig_fill(p, pct)}"></span></div>'
            f'<span class="rq-fig-label">Resets {esc(at)} · {esc(rel)}</span></div>')


def tile(p, label, value, dim=False, note=None):
    """The same in half the width: the window's name above the figure, a shorter reset."""
    if value is None:
        return (f'<div class="rq-fig" role="img" aria-label="{label}: no report yet"><span class="rq-fig-label">{label}</span><span class="rq-fig-value rq-fig-none">—</span>'
                f'<div class="rq-track"></div><span class="rq-fig-label">{esc(note or "No report yet")}</span></div>')
    pct, at, rel = value
    word = "" if dim else fig_word(pct)
    text = note or f'{at} · {rel.replace("in ", "")}'
    return (f'<div class="rq-fig" role="img" title="Resets {esc(at)}, {esc(rel)}" aria-label="{label}: {pct}% used{", " + word if word else ""}. {esc(note or "Resets " + at + ", " + rel)}">'
            f'<span class="rq-fig-label">{label}{" · " + word if word else ""}</span><span class="rq-fig-value{" rq-fig-none" if dim else ""}">{pct}%</span>'
            f'<div class="rq-track"><span class="rq-fill" style="width: {pct}%; background: {fig_fill(p, pct, dim)}"></span></div>'
            f'<span class="rq-fig-label">{esc(text)}</span></div>')


def source_line(p, text=None):
    text = text or p["source"]
    return f'<span class="rq-source" style="display: block; padding: 4px 12px 8px" title="{esc(text)}">{esc(text)}</span>'


def usage_d(providers=None, short=False):
    body = ""
    for p in providers or (CLAUDE, CODEX):
        body += (f'<div class="rq-pname">{logo(p)}{p["name"]}</div><div class="rq-figs">{figure(p, "5 hours", p["five"])}{figure(p, "Week", p["week"])}</div>' + source_line(p))
    return f'<aside class="ad-island rq-usage{" is-short" if short else ""}" aria-label="Usage">{usage_head()}{body}</aside>'


def seg_label(p):
    worst = max(p["five"][0], p["week"][0]) if p.get("five") else None
    return f'{p["name"]} {worst}%' if worst is not None else f'{p["name"]} —'


def usage_e(shown=None, other=None, short=False):
    shown, other = shown or CLAUDE, other or CODEX
    seg = (f'<div class="rq-seghead ad-native"><div class="ad-segmented" role="tablist" aria-label="Provider"><button class="is-on" role="tab">{seg_label(shown)}</button>'
           f'<button role="tab">{seg_label(other)}</button></div></div>')
    return (f'<aside class="ad-island rq-usage{" is-short" if short else ""}" aria-label="Usage">{usage_head()}{seg}'
            f'<div class="rq-figs">{figure(shown, "5 hours", shown["five"])}{figure(shown, "Week", shown["week"])}</div>'
            f'<div class="rq-foot">{logo(shown, 14)}<span class="rq-source">{esc(shown["source"])}</span></div></aside>')


def usage_head_f():
    chevron = '<svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true" style="margin-left: auto; color: var(--text-secondary)"><path d="M3 4.5 6 7.5 9 4.5" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>'
    return f'<div class="rq-usage-head">Usage{chevron}</div>'


def tiles_f(p, dim=False, five_note=None, week_note=None, source=None):
    return (f'<div class="rq-pname">{logo(p)}{p["name"]}</div><div class="rq-figs is-row">{tile(p, "5 hours", p["five"], dim, five_note)}{tile(p, "Week", p["week"], False, week_note)}</div>'
            + source_line(p, source))


def nothing_f(p, words):
    return f'<div class="rq-pname">{logo(p)}{p["name"]}</div><span class="rq-empty" style="display: block; padding: 4px 12px 10px">{esc(words)}</span>'


def usage_f(providers=None, short=False):
    body = "".join(tiles_f(p) for p in providers or (CLAUDE, CODEX))
    return f'<aside class="ad-island rq-usage{" is-short" if short else ""}" aria-label="Usage">{usage_head_f()}{body}</aside>'


def split_panel(b, usage):
    """The side panel split in height: Files above, Usage below; the gap between them resizes both."""
    top = ('<aside class="ad-island" aria-label="Side panel" style="flex: 1; min-height: 0; overflow: hidden"><div style="padding: 10px 10px 6px">'
           + b.xi("SegmentedControl", label="Side panel", options=["Files", "Changes", "Session", "Timeline"], value=0)
           + '</div><div style="padding: 4px 12px 8px; display: flex; flex-direction: column; gap: 2px">'
           + f'<span><b style="font-weight: 600">lumen-shop</b> <span class="ad-muted">· Shared folder</span></span><span class="ad-secondary ad-muted">{esc(P.FOLDER)}</span></div>'
           + P.tree(b) + "</aside>")
    return f'<div class="ad-column" style="width: var(--side-panel-width); flex: none">{top}{usage}</div>'


USAGE_COMMON = ("\n\nIn every layout: the values only from sessions AIDesk started (Claude Code's status line, Codex's rate_limits events): no network, no tokens, nothing written to ~/.claude or ~/.codex. "
                "Each value says when and from which session it was reported (the full moment and the session in its tooltip); a time and a % in words, the colour only repeats them: blue, amber from 80%, red from 95%. "
                "The gap above the island resizes it; a chevron in its header folds it to one line; it updates only when a CLI reports. "
                "✳ and › are the app's marks for the agents; the providers' own logos can replace them if the user supplies the files.")


@board("Request-Usage-A.dc.html", "F12.A Two cards with bars, half of the panel", "usage",
       "F12.A Cards\n\nEach provider: its name, 5-hour and weekly bars with the % and the reset in words, the source line. Half of the panel's height at this window; everything readable without a tooltip, including how long until the reset. The tree loses the most room." + USAGE_COMMON)
def _usage_a(b):
    return full_window(b, P.sidebar(b), right=split_panel(b, usage_cards()))


@board("Request-Usage-B.dc.html", "F12.B One compact table", "usage",
       "F12.B Table\n\nOne line per provider, the two windows as columns: %, a bar and the reset's clock time. Takes a third of the height and keeps the tree. The time since the report is its clock time; the session is in the tooltip; \"in 3 h\" is not shown." + USAGE_COMMON)
def _usage_b(b):
    return full_window(b, P.sidebar(b), right=split_panel(b, usage_table()))


@board("Request-Usage-C.dc.html", "F12.C Rings", "usage",
       "F12.C Rings\n\nTwo rings per provider. Glanceable and the most decorative; as tall as A with less written, and a ring is harder to compare than a bar. The ring repeats the % in its middle." + USAGE_COMMON)
def _usage_c(b):
    return full_window(b, P.sidebar(b), right=split_panel(b, usage_rings()))


FIGURES_COMMON = ("\n\nAfter the user's example (2026-10-30): a large %, the window in a pill, a thick bar, the reset in words. "
                  "Its clock and battery are not taken, and neither is its moving \"Reticulating…\" line: an animation would be constant load, and F12 updates only when a CLI reports. "
                  "The bar is blue, as the user decided; orange and \"high\" from 80%, red and \"critical\" from 95%, \"limit\" at 100%. The agents' own colour logos name them; the 20 px figure is a new type token."
                  + USAGE_COMMON.replace(" ✳ and › are the app's marks for the agents; the providers' own logos can replace them if the user supplies the files.", ""))


@board("Request-Usage-D.dc.html", "F12.D Large figures, stacked", "usage",
       "F12.D Stacked, the closest to the example\n\nEach provider: two cards, one under the other, with everything in words. The tallest layout: at this window it takes about two thirds of the panel and leaves the tree the least; the panel's gap can give it more." + FIGURES_COMMON)
def _usage_d(b):
    return full_window(b, P.sidebar(b), right=split_panel(b, usage_d()))


@board("Request-Usage-E.dc.html", "F12.E Large figures, one provider at a time", "usage",
       "F12.E One provider at a time\n\nThe example's picture at its full size, for the provider chosen in the control; the control's other side carries that provider's higher %, so nothing is out of sight entirely. About half of D's height, so the tree keeps its room; one click to read the other's windows and reset times. The choice is kept." + FIGURES_COMMON)
def _usage_e(b):
    return full_window(b, P.sidebar(b), right=split_panel(b, usage_e(short=True)))


@board("Request-Usage-F.dc.html", "F12.F Large figures, side by side (chosen)", "usage",
       "F12.F Tiles — the user's choice (2026-10-30), with the agents' colour logos and blue bars\n\nBoth windows in one row per provider, both providers in sight. About two thirds of D's height; the figures stay large; the reset is its clock time and a shorter \"3 h 18 min\", the rest in the tooltip." + FIGURES_COMMON)
def _usage_f(b):
    return full_window(b, P.sidebar(b), right=split_panel(b, usage_f(short=True)))


@board("Request-Usage-F-States.dc.html", "F12.F Every state of the chosen layout", "usage",
       "F12.F The states\n\n"
       "1 Reported. 2 One agent reported, the other not yet (N1 for that one). 3 Nothing yet (N1). 4 One window not reported: a dash, not 0%.\n"
       "5 High: orange from 80%. 6 Critical: red from 95%. 7 The limit reached: 100%, and when it comes back.\n"
       "8 The reset passed with no report since: the old % dimmed and the fact said; AIDesk does not assume 0%. 9 An old report from a session already closed: the % stands, with its age.\n"
       "10 Folded by the chevron to one line: the higher % per agent, with its colour and word when it matters. 11 The tooltip: the full moment and the session. 12 The gap made the island short: it scrolls inside.\n\n"
       "A value stays as reported until a CLI reports again. Use from a terminal outside AIDesk is not seen until the next report.", w=1680, h=1500)
def _usage_f_states(b):
    high = dict(CLAUDE, five=(84, "17:40", "in 3 h 18 min"), week=(62, "Mon 9:00", "in 2 days"))
    critical = dict(CLAUDE, five=(97, "17:40", "in 3 h 18 min"), week=(88, "Mon 9:00", "in 2 days"))
    limit = dict(CLAUDE, five=(100, "17:40", "in 3 h 18 min"), week=(88, "Mon 9:00", "in 2 days"))
    one_window = dict(CODEX, week=None)
    no_claude = "No report yet in this launch. It comes with the first Claude Code session AIDesk starts."
    no_codex = "No report yet in this launch. It comes with the first Codex turn in AIDesk."
    head = usage_head_f()
    def fold(rows):
        return ('<div class="rq-usage-head" style="border-bottom: 0">Usage' + "".join(
            f'<span class="rq-fold" style="margin-left: {"auto" if i == 0 else "8px"}">{logo(p, 14)}<b class="rq-num" style="font-weight: 600; color: {colour}">{pct}%</b>{f"<span class=rq-small>{word}</span>" if word else ""}</span>'
            for i, (p, pct, colour, word) in enumerate(rows)) + "</div>")
    tooltip = ('<div class="rq-tip" role="tooltip"><b style="font-weight: 600">Claude Code · 5 hours</b><span>42% used</span><span>Resets today 17:40, in 3 h 18 min</span>'
               '<span class="rq-small">Reported 30 Oct 2026, 14:21:08</span><span class="rq-small">From Checkout totals, lumen-shop</span></div>')
    states = [
        ("1 Reported", head + tiles_f(CLAUDE) + tiles_f(CODEX)),
        ("2 The other agent: nothing yet", head + tiles_f(CLAUDE) + nothing_f(CODEX, no_codex)),
        ("3 Nothing yet (N1, chosen)", head + nothing_f(CLAUDE, no_claude) + nothing_f(CODEX, no_codex)),
        ("4 One window not reported", head + tiles_f(one_window)),
        ("5 High: orange from 80%", head + tiles_f(high)),
        ("6 Critical: red from 95%", head + tiles_f(critical)),
        ("7 The limit reached", head + tiles_f(limit)),
        ("8 The reset passed, no report since", head + tiles_f(CLAUDE, dim=True, five_note="Was reset 12:30", source="Reported 11:48:02 · Checkout totals")),
        ("9 An old report, the session closed", head + tiles_f(CLAUDE, source="Reported 3 h ago · Checkout totals, closed")),
        ("10 Folded", fold([(CLAUDE, 42, "var(--text-primary)", ""), (CODEX, 30, "var(--text-primary)", "")])
         + '<div style="height: 1px; background: var(--separator)"></div>'
         + fold([(CLAUDE, 97, "var(--status-error)", "critical"), (CODEX, 84, "var(--status-warning)", "high")])),
        ("11 The tooltip of a tile", head + tiles_f(CLAUDE) + tooltip),
        ("12 Short: it scrolls inside", f'<div style="height: 150px; overflow: hidden; position: relative">{head + tiles_f(CLAUDE)}<span class="rq-scroll"></span></div>'),
    ]
    out = ""
    for theme in ("light", "dark"):
        cells = "".join(f'<div class="rq-card"><p class="rq-caption" style="margin: 0">{esc(t)}</p><aside class="ad-island" aria-label="{esc(t)}" style="position: relative; overflow: visible">{inner}</aside></div>' for t, inner in states)
        out += f'<div class="ad-root rq-cards" data-theme="{theme}" style="height: 750px; box-sizing: border-box; flex-wrap: wrap; align-content: flex-start">{cells}</div>'
    return f'<div style="width: 1680px; height: 1500px; overflow: hidden">{out}</div>'


@board("Request-Usage-Figures.dc.html", "F12 D, E and F compared · reported, high, nothing yet (N1)", "usage",
       "F12 D, E and F in both themes, with the states they would have: reported, high, and the user's choice N1 for \"nothing reported yet\".", w=2240, h=980)
def _usage_figures(b):
    high = dict(CLAUDE, five=(84, "17:40", "in 3 h 18 min"), week=(97, "Mon 9:00", "in 2 days"))
    none_claude = "No report yet in this launch. It comes with the first Claude Code session AIDesk starts."
    none_codex = "No report yet in this launch. It comes with the first Codex turn in AIDesk."
    nothing = usage_head() + empty_provider(CLAUDE, none_claude) + empty_provider(CODEX, none_codex)
    silent = dict(CODEX, five=None, week=None)
    states = [("D Reported", usage_d(short=True)), ("D High", usage_d((high,), short=True)), ("D, F Nothing yet (N1)", f'<aside class="ad-island rq-usage is-short">{nothing}</aside>'),
              ("E Reported", usage_e(short=True)), ("E High", usage_e(high, short=True)),
              ("E The other has nothing yet", usage_e(CLAUDE, silent, short=True)),
              ("F Reported", usage_f(short=True)), ("F High", usage_f((high,), short=True))]
    out = ""
    for theme in ("light", "dark"):
        out += f'<div class="ad-root rq-cards" data-theme="{theme}" style="height: 490px; box-sizing: border-box">' + "".join(figure_card(t, inner) for t, inner in states) + "</div>"
    return f'<div style="width: 2240px; height: 980px; overflow: hidden">{out}</div>'


def figure_card(title, inner):
    return f'<div class="rq-card"><p class="rq-caption" style="margin: 0">{esc(title)}</p>{inner}</div>'


def card(title, inner):
    return f'<div class="rq-card"><p class="rq-caption" style="margin: 0; min-height: 28px">{esc(title)}</p><aside class="ad-island" aria-label="{esc(title)}">{inner}</aside></div>'


def usage_head():
    return '<div class="rq-usage-head">Usage</div>'


def empty_provider(p, words):
    return (f'<div class="rq-provider"><div class="rq-provider-name">{mark(p)}{p["name"]}</div>'
            f'<span class="rq-empty">{esc(words)}</span></div>')


@board("Request-Usage-States.dc.html", "F12 States · \"nothing reported yet\": N1 chosen", "usage",
       "F12 The states, drawn on layout A\n\n"
       "• Reported: as the layouts.\n• High: amber from 80%, red from 95%; the words stay.\n"
       "• A window's reset has passed with no report since: the old % dimmed and the fact said; AIDesk does not assume 0%.\n"
       "• An old report: the % stands, with its age; AIDesk cannot know what happened outside its sessions (another terminal uses the same limit).\n\n"
       "Nothing reported yet in this launch — the user chose N1 (2026-10-30):\n"
       "• N1 (chosen) Says so in one line per provider, and from what it will come. No number that could be wrong.\n"
       "• N2 Keeps the last launch's values, dimmed, with their moment. A number at once, but an old one; AIDesk then stores it (a setting row, no migration).\n"
       "• N3 No row for a provider with no report; the whole island folds to one line with none. The quietest, but the panel changes its height when a first report comes.", w=1980, h=860)
def _usage_states(b):
    high = dict(CLAUDE, five=(84, "17:40", "in 3 h 18 min"), week=(97, "Mon 9:00", "in 2 days"))
    states = [
        ("Reported", usage_head() + provider_card(CLAUDE) + provider_card(CODEX)),
        ("High: amber from 80%, red from 95%", usage_head() + provider_card(high)),
        ("The reset passed, no report since", usage_head() + provider_card(CLAUDE, dim=True, five_note="Was reset at 12:30 · no report since",
                                                                         source="Reported 11:48:02 · Checkout totals")),
        ("An old report", usage_head() + provider_card(CLAUDE, source="Reported 3 h ago · Checkout totals")),
        ("N1 Nothing yet: says so (chosen)", usage_head()
         + empty_provider(CLAUDE, "No report yet in this launch. It comes with the first Claude Code session AIDesk starts.")
         + empty_provider(CODEX, "No report yet in this launch. It comes with the first Codex turn in AIDesk.")),
        ("N2 Nothing yet: the last launch's values", usage_head() + provider_card(CLAUDE, dim=True, five_note="From the last launch", week_note="From the last launch",
                                                                                source="Reported yesterday 18:40 · not this launch")),
        ("N3 Nothing yet: no row", '<div class="rq-usage-head" style="border-bottom: 0">Usage<span class="ad-muted" style="font-weight: 400; margin-left: auto; font-size: 11px">no report yet</span></div>'),
    ]
    out = ""
    for theme in ("light", "dark"):
        cards = "".join(card(t, inner) for t, inner in states)
        out += f'<div class="ad-root rq-cards" data-theme="{theme}" style="height: 430px; box-sizing: border-box">{cards}</div>'
    return f'<div style="width: 1980px; height: 860px; overflow: hidden">{out}</div>'


SYSTEM_CARDS = {
    "AppIcon": ("Brand", 330,
                "The app icon — direction B, **Prompt and dot**, the user's choice of 2026-10-30 (phase 16, F11), with its drawing for 32 pt and below. The drawings are in `brand/app-icon`; the other directions stay on the prototype's page \"Requests · phase 16\".\n\nSwift: `AppIcon` in `AIDesk/Assets.xcassets`, written by `design/scripts/app_icon.py`.\n"),
    "AgentLogos": ("Brand", 170,
                   "The agents' colour logos (phase 16, F12): only to name the agent in the Usage island; a tab and a row keep their marks `✳` and `›`. The files and their licence note are in `brand/agents`.\n\nSwift: `AgentClaude` and `AgentCodex` in `AIDesk/Assets.xcassets`, at 16 pt in a provider's line and 14 pt in a folded header.\n"),
    "UsagePanel": ("Side column", 580,
                   "The Usage island (phase 16, F12): layout F, the user's choice of 2026-10-30, with the agents' logos, blue bars and N1 for nothing yet. It sits under the side panel and hides with it.\n\n"
                   "Swift: `UsageIsland`, its column `SideColumn`, the values `UsageBoard` and `ProviderUsage`.\n\n"
                   "- **A provider:** its logo and name; two tiles, 5 hours and Week: the window's name, the % in `usage-figure`, a bar of `usage-bar-height`, the reset as \"17:40 · 3 h 18 min\". Under them the source: \"Reported 14:21:08 · Checkout totals\", after an hour \"Reported 3 h ago · Checkout totals, closed\". The tile's tooltip has the full moment and the session.\n"
                   "- **The colour only repeats the words:** `status-brand`, `status-warning` and the word \"high\" from 80%, `status-error` and \"critical\" from 95%, \"limit\" at 100%.\n"
                   "- **What it does not know it says:** a window with no report is a dash, never 0%; a reset that passed with no report since dims the old % (`text-secondary`, a `text-disabled` bar) and says \"Was reset 12:30\"; nothing yet is N1, one sentence for each provider; hooks off for a provider says so.\n"
                   "- **The chevron** in its `bar-height` header folds it to one line: the higher % per agent with its colour and word. The gap above it resizes it (`usage-island-height` by default, at least 72 pt); it scrolls inside. Height and fold are kept with the window's layout; the values are not stored: \"nothing yet\" is true after a launch.\n"
                   "- It changes only when a CLI reports; while a report is shown its words about time follow the minute.\n"),
    "DragReorder": ("States", 280,
                    "Reordering by drag (phase 16, F9 and F17). Dragging starts after 4 pt, so a click still selects.\n\n"
                    "Swift: `ReorderDrag`, `ReorderRows` in `Shell/ReorderDrag.swift`; the rules in `Reorder` of AIDeskCore.\n\n"
                    "- **A project row:** the row lifts under the pointer (`popup-background`, `popup-border`, `shadow-popup`), its place dims to 35%, a 2 pt `accent` line with a dot shows where it lands. It moves only within its own section (Pinned, a group, the rest); elsewhere there is no line and a drop puts it back.\n"
                    "- **A tab:** it lifts, and the others open a gap of `selection-active` where it lands; they slide in at most 150 ms, with Reduce Motion they jump.\n"
                    "- The list and the tab row scroll at their edges. The keyboard: Move Up / Move Down (⇧⌥⌘↑ ↓), Move Tab Left / Right (⇧⌥⌘[ ]); VoiceOver has the same actions on a row.\n"),
    "HideUntil": ("States", 210,
                  "Hide Until… (phase 16, F10): the times as in Slack, the user's decision of 2026-10-30. Only the row hides: its sessions keep running, and a waiting agent still reaches the Attention island and the notifications.\n\n"
                  "Swift: `HideUntilChoice`, `HideUntilText` in AIDeskCore; `AppModel+HideUntil`; the sheet `HideUntilSheet`.\n\n"
                  "- **The submenu** is native: 30 Minutes, 1 Hour, 3 Hours, Tomorrow 9:00, Monday 9:00, Custom…; on a row hidden until a time its first line says until when, and Show Now comes first.\n"
                  "- **A hidden row** is in the folded Hidden group; its second line says until when, its tooltip the exact moment. At that moment it goes back to its place, with no notification.\n"
                  "- **Custom…** is a native sheet with date and time; a moment in the past keeps Hide off and says why.\n"),
}


def preview(title, group, height, body):
    style = "body{margin:0;font-family:var(--font-ui);font-size:13px;line-height:16px;background:var(--window-background);color:var(--text-primary)}" + CSS.replace("\n", "")
    return (f'<!-- @dsCard group="{group}" height={height} -->\n<!doctype html>\n<html lang="en">\n<head><meta charset="utf-8"><title>{title} — preview</title>'
            f"<style>{style}</style></head>\n<body>\n{body}\n</body>\n</html>\n")


def react_preview(title, group, height, script):
    """A card drawn with the system's own components, as the other cards are."""
    return (f'<!-- @dsCard group="{group}" height={height} -->\n<!doctype html>\n<html lang="en">\n<head><meta charset="utf-8"><title>{title} — preview</title>'
            f'<style>{CSS.replace(chr(10), "")}</style></head>\n<body class="ad-preview">\n<div id="root"></div>\n<script>\nvar A = window.AIDesk, h = React.createElement;\n'
            f"ReactDOM.createRoot(document.getElementById('root')).render(\n{script}\n);\n</script>\n</body>\n</html>\n")


DRAG_SCRIPT = """  h('div', { className: 'ad-stack', style: { gap: 16 } },
    h('div', { className: 'ad-preview-island', style: { position: 'relative', width: 240 } },
      h('div', { style: { width: 240 } },
        h(A.SectionHeader, null, 'Projects'),
        h('div', { className: 'rq-ghost' }, h(A.ListRow, { icon: 'folder', title: 'orbit-docs', detail: '2 sessions · 1 finished' })),
        h(A.ListRow, { icon: 'folder', title: 'sandbox', detail: '1 session' }),
        h('div', { className: 'rq-drop' }),
        h(A.ListRow, { icon: 'folder', title: 'mercury-mail', detail: '2 sessions' }))),
    h('div', { className: 'ad-preview-island' },
      h('div', { className: 'ad-hrow', style: { gap: 0, alignItems: 'center' } },
        h(A.Tab, { agent: 'claude', title: 'Checkout totals', state: 'working', selected: true, closable: true }),
        h('div', { className: 'rq-tabgap', 'aria-hidden': true }),
        h(A.Tab, { agent: 'codex', title: 'Fix flaky invoice test', closable: true }),
        h('div', { className: 'rq-lifttab', style: { position: 'static', marginLeft: 16 } }, h(A.Tab, { title: 'Dev server', mark: '$', closable: true })))))"""

HIDE_SCRIPT = """  h('div', { className: 'ad-hrow', style: { gap: 16, alignItems: 'flex-start' } },
    h(A.Menu, { sections: [{ items: [{ label: 'Hide Project' }, { label: 'Hide Until…', submenu: true, hover: true }] }] }),
    h(A.Menu, { sections: [{ items: [{ label: '30 Minutes' }, { label: '1 Hour', hover: true }, { label: '3 Hours' }] }, { items: [{ label: 'Tomorrow 9:00' }, { label: 'Monday 9:00' }] }, { items: [{ label: 'Custom…' }] }] }),
    h('div', { className: 'ad-preview-island' },
      h('div', { style: { width: 240 } },
        h(A.SectionHeader, { chevron: true, open: true, count: 3 }, 'Hidden'),
        h(A.ListRow, { icon: 'folder', title: 'orbit-docs', detail: 'until 15:21 · 1 waiting', badge: { count: 1, kind: 'warning' } }),
        h(A.ListRow, { icon: 'folder', title: 'quill-cms', detail: 'until tomorrow 9:00 · 1 running' }),
        h(A.ListRow, { icon: 'folder', title: 'tide-tools', detail: 'hidden · no time' }))))"""


def write_system_cards():
    """The cards of what phase 16 added, drawn with the same parts as the boards."""
    system = ROOT.parent / "system" / "components"
    cells = "".join(f'<div style="display:flex;flex-direction:column;align-items:center;gap:8px">{icon(key, 128)}'
                    f'<div style="display:flex;align-items:center;gap:8px">{icon(key, 32)}{icon(key, 16)}</div><b style="font-weight:600">{key} · {esc(ICONS[key][0])}</b></div>'
                    for key in ("B",))
    high = dict(CLAUDE, five=(84, "17:40", "in 3 h 18 min"), week=(62, "Mon 9:00", "in 2 days"))
    critical = dict(CLAUDE, five=(97, "17:40", "in 3 h 18 min"), week=(100, "Mon 9:00", "in 2 days"))
    head = usage_head_f()
    fold = ('<div class="rq-usage-head" style="border-bottom: 0">Usage'
            f'<span class="rq-fold" style="margin-left: auto">{logo(CLAUDE, 14)}<b class="rq-num" style="font-weight: 600; color: var(--status-error)">97%</b><span class="rq-small">critical</span></span>'
            f'<span class="rq-fold" style="margin-left: 8px">{logo(CODEX, 14)}<b class="rq-num" style="font-weight: 600">30%</b></span></div>')
    states = [("Reported", head + tiles_f(CLAUDE) + tiles_f(CODEX)),
              ("Nothing yet (N1)", head + nothing_f(CLAUDE, "No report yet in this launch. It comes with the first Claude Code session AIDesk starts.")
               + nothing_f(CODEX, "No report yet in this launch. It comes with the first Codex turn in AIDesk.")),
              ("One window not reported", head + tiles_f(dict(CODEX, week=None))),
              ("High", head + tiles_f(high)), ("Critical and the limit", head + tiles_f(critical)),
              ("The reset passed", head + tiles_f(CLAUDE, dim=True, five_note="Was reset 12:30", source="Reported 11:48:02 · Checkout totals")),
              ("An old report", head + tiles_f(CLAUDE, source="Reported 3 h ago · Checkout totals, closed")),
              ("Folded", fold)]
    usage = "".join(f'<div class="rq-card"><p class="rq-caption" style="margin: 0">{esc(t)}</p><aside class="ad-island" aria-label="{esc(t)}">{inner}</aside></div>' for t, inner in states)
    logos = "".join(f'<div style="display:flex;align-items:center;gap:8px">{logo(p, 32)}{logo(p, 16)}{logo(p, 14)}<b style="font-weight:600">{p["name"]}</b></div>' for p in (CLAUDE, CODEX))
    pages = {"AppIcon": preview("AppIcon", "Brand", 330, f'<div class="ad-root" style="display:flex;gap:32px;padding:24px;justify-content:center">{cells}</div>'),
             "AgentLogos": preview("AgentLogos", "Brand", 170, f'<div class="ad-root" style="display:flex;gap:32px;padding:24px;justify-content:center">{logos}</div>'),
             "UsagePanel": preview("UsagePanel", "Side column", 580, f'<div class="ad-root rq-cards" style="display:flex;flex-wrap:wrap;gap:12px;padding:12px;align-items:flex-start">{usage}</div>'),
             "DragReorder": react_preview("DragReorder", "States", 280, DRAG_SCRIPT),
             "HideUntil": react_preview("HideUntil", "States", 210, HIDE_SCRIPT)}
    for name, (group, height, words) in SYSTEM_CARDS.items():
        folder = system / name
        folder.mkdir(exist_ok=True)
        (folder / "README.md").write_text(words, encoding="utf-8")
        (folder / "preview.html").write_text(pages[name], encoding="utf-8")


GROUPS = [
    ("order", "F9 and F17 · The order of projects and tabs"),
    ("hide", "F10 · Hide Until…"),
    ("icon", "F11 · The app icon — the user chose B"),
    ("usage", "F12 · Usage in the lower half of the side panel — the user chose F with the agents' logos and blue bars, N1 for nothing yet"),
]


def main():
    canvas_path = ROOT / "canvas.json"
    canvas = json.loads(canvas_path.read_text(encoding="utf-8"))
    for name in [k for k, v in canvas["boards"].items() if v.get("page") == PAGE]:
        del canvas["boards"][name]
    canvas["order"] = [n for n in canvas["order"] if n in canvas["boards"]]
    canvas["notes"] = {k: v for k, v in canvas["notes"].items() if v.get("page") != PAGE}
    canvas["pages"] = [p for p in canvas["pages"] if p["id"] != PAGE] + [{"id": PAGE, "name": "Requests · phase 16"}]
    canvas["launch"] = {"view": "canvas", "page": PAGE}
    y = 0
    for group, label in GROUPS:
        members = [bd for bd in BOARDS if bd["group"] == group]
        canvas["notes"][f"r-group-{group}"] = {"x": 0, "y": y - 260, "text": label, "kind": "title1",
                                               "maxW": sum(m["w"] + 80 for m in members) - 80, "page": PAGE}
        x = 0
        for bd in members:
            b = P.Board()
            markup = bd["fn"](b)
            vals = {k: v for k, v in b.vals.items() if v is not None}
            text = P.page(bd["title"], markup, vals, bd["w"], bd["h"])
            text = text.replace("a:hover{color:var(--text-link)}</style>", "a:hover{color:var(--text-link)}" + CSS.replace("\n", "") + "</style>", 1)
            (ROOT / bd["file"]).write_text(text, encoding="utf-8")
            canvas["boards"][bd["file"]] = {"x": x, "y": y, "w": bd["w"], "h": bd["h"], "title": bd["title"], "page": PAGE}
            canvas["order"].append(bd["file"])
            canvas["notes"][f"r-note-{bd['file'][:-8]}"] = {"x": x, "y": y + bd["h"] + 40, "w": 900, "maxH": 640, "text": bd["note"],
                                                            "size": "m", "fill": "gray", "page": PAGE}
            x += bd["w"] + 80
        y += max(m["h"] for m in members) + 40 + 640 + 260 + 120
    canvas_path.write_text(json.dumps(canvas, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    write_system_cards()
    print(f"{len(BOARDS)} request boards and {len(SYSTEM_CARDS)} system cards written")


if __name__ == "__main__":
    main()
