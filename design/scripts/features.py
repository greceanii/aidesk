#!/usr/bin/env python3
"""Writes the boards of phase 21 (the first week's features) into
design/prototype/ and their entries into design/prototype/canvas.json, on the
page "Features · phase 21". The other pages are kept.

Groups (the user's list of 2026-11-05):
  F36  Larger agent icons in the session tabs (sizes to choose from).
  F31  Codex — Full Access: the "+ Session" item and the tab's mark.
  F26  The play button beside a command an agent suggests with `!`.
  F28  The history of the last 20 notifications in the Attention island.
  F29  Tab groups as in Chrome.
  F32  Markdown: Code / Split / Preview.
  F33  Search: in the file, in all files, go to a file.

Every board shows its parts in the light theme above and the dark theme below,
drawn with the system's components (`x-import`) and its tokens; what the system
does not have yet is drawn in the board's helmet (`ft-`). Where the user
chooses, the variants are lettered (A, B, C); the user's choices of 2026-11-06 say "chosen".
The data are invented fixtures. Fixture "now": Friday 6 November 2026, 14:21.

Usage: python3 design/scripts/features.py   (Python 3.9, standard library only)
"""

import importlib.util
import json
import pathlib

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("proposals", HERE / "proposals.py")
X = importlib.util.module_from_spec(spec)
spec.loader.exec_module(X)
P = X.P

ROOT = P.ROOT
esc = P.esc
PAGE = "features"
LOGOS = {name: (ROOT.parent / "system" / "brand" / "agents" / f"{name}.svg").read_text(encoding="utf-8")
         for name in ("claude", "codex")}

CSS = X.CSS + """
.ft-rows{display:flex;flex-direction:column}
.ft-row{display:flex;gap:18px;padding:18px 22px;background:var(--window-background);color:var(--text-primary);align-items:flex-start;box-sizing:border-box;position:relative}
.ft-theme{position:absolute;left:6px;top:18px;font-size:10px;line-height:12px;color:var(--text-secondary);writing-mode:vertical-rl;transform:rotate(180deg)}
.ft-card{display:flex;flex-direction:column;gap:6px;flex:none}
.ft-cap{font-size:11px;line-height:14px;font-weight:600;color:var(--text-muted);margin:0;min-height:14px}
.ft-cap em{font-style:normal;color:var(--accent)}
.ft-island{background:var(--island-background);border-radius:var(--island-radius);overflow:hidden;position:relative;display:flex;flex-direction:column}
.ft-tabrow{height:var(--tab-row-height);flex:none;display:flex;align-items:center;padding:0 var(--space-4);border-bottom:var(--stroke-hairline) solid var(--separator);position:relative}
.ft-tabrow .ad-tab{position:relative}
.ft-mark{font-family:var(--font-mono);flex:none;text-align:center;display:inline-flex;align-items:center;justify-content:center}
.ft-logo{flex:none;display:inline-flex}
.ft-logo svg{width:100%;height:100%}
.ft-plus{width:24px;height:24px;display:flex;align-items:center;justify-content:center;color:var(--text-muted);flex:none}
.ft-end{margin-left:auto;display:flex;align-items:center;gap:2px;color:var(--text-muted);padding-right:4px}
.ft-allbtn{white-space:nowrap;display:flex;align-items:center;gap:4px;height:24px;padding:0 6px;font-size:12px;color:var(--text-primary)}
.ft-tip{position:absolute;z-index:6;padding:6px 9px;border-radius:6px;background:var(--popup-background);border:1px solid var(--popup-border);box-shadow:var(--shadow-popup);font-size:11px;line-height:14px;white-space:pre;color:var(--text-primary)}
.ft-tip b{font-weight:600}
.ft-tip .ft-sub{color:var(--text-secondary)}
.ft-chip{display:inline-flex;align-items:center;gap:3px;height:16px;padding:0 5px;border-radius:var(--control-radius);font-size:10px;line-height:12px;font-weight:600;white-space:nowrap;flex:none}
.ft-chip.k-warning{background:var(--warning-background);color:var(--text-warning);box-shadow:inset 0 0 0 1px var(--warning-border)}
.ft-fa{color:var(--status-warning);display:inline-flex;flex:none}
.ft-paneheader{height:var(--bar-height);display:flex;align-items:center;gap:8px;padding:0 12px;border-bottom:1px solid var(--separator);white-space:nowrap}
.ft-paneheader b{font-weight:600}
.ft-term{font-family:var(--font-mono);font-size:12px;line-height:15px;background:var(--terminal-background);color:var(--terminal-foreground);padding:6px 0;font-variant-ligatures:none;position:relative;flex:1}
.ft-tl{white-space:pre;padding:0 8px 0 26px;min-height:15px;position:relative}
.ft-tl.is-cmd{background:var(--row-hover)}
.ft-play{position:absolute;left:6px;top:-1px;width:16px;height:16px;border-radius:50%;display:flex;align-items:center;justify-content:center;background:var(--accent);color:var(--text-on-accent)}
.ft-play svg{display:block}
.ft-play.is-off{background:transparent;color:var(--text-disabled);box-shadow:inset 0 0 0 1px var(--text-disabled)}
.ft-play.is-hover{box-shadow:0 0 0 3px var(--selection-active)}
.ft-play.is-end{position:static;display:inline-flex;vertical-align:-3px;margin-left:8px}
.ft-runpop{position:absolute;z-index:6;width:430px;padding:10px 12px;border-radius:var(--popup-radius);background:var(--popup-background);border:1px solid var(--popup-border);box-shadow:var(--shadow-popup);display:flex;flex-direction:column;gap:6px;font-family:var(--font-ui);font-size:12px;line-height:15px;white-space:normal}
.ft-runpop code{font-family:var(--font-mono);font-size:12px;line-height:16px;background:var(--inset-background);border-radius:var(--control-radius);padding:6px 8px;white-space:pre-wrap;word-break:break-all;color:var(--text-primary)}
.ft-runpop .ft-sub{color:var(--text-secondary);font-size:11px;line-height:14px}
.ft-runpop b{font-weight:600}
.ft-list{display:flex;flex-direction:column;padding:2px 0 6px}
.ft-sect{display:flex;align-items:center;gap:6px;height:30px;padding:0 8px 0 12px;font-weight:600;flex:none}
.ft-sect .ft-count{font-weight:400;color:var(--text-secondary)}
.ft-sect .ft-right{margin-left:auto;display:flex;align-items:center;gap:6px;font-weight:400}
.ft-nrow{display:grid;grid-template-columns:16px 1fr auto;column-gap:8px;padding:4px 8px;margin:0 4px;border-radius:var(--row-selection-radius);align-items:start}
.ft-nrow.is-hover{background:var(--row-hover)}
.ft-nrow .ft-ico{padding-top:1px;color:var(--text-muted)}
.ft-nrow .ft-t{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.ft-nrow .ft-d{grid-column:2;font-size:11px;line-height:14px;color:var(--text-muted);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.ft-nrow .ft-time{font-size:11px;line-height:16px;color:var(--text-secondary);font-variant-numeric:tabular-nums}
.ft-nrow.is-gone .ft-t{color:var(--text-muted)}
.ft-foot{display:flex;align-items:center;gap:8px;padding:6px 12px 8px;border-top:1px solid var(--separator);font-size:11px;line-height:14px;color:var(--text-secondary)}
.ft-link{color:var(--text-link);font-weight:600}
.ft-iconbtn{width:22px;height:22px;border-radius:var(--control-radius);display:inline-flex;align-items:center;justify-content:center;color:var(--text-muted);position:relative}
.ft-iconbtn.is-on{background:var(--selection-active);color:var(--accent)}
.ft-iconbtn .ft-num{position:absolute;right:-3px;top:-3px;min-width:12px;height:12px;padding:0 2px;border-radius:6px;background:var(--text-secondary);color:var(--island-background);font-size:9px;line-height:12px;font-weight:600;text-align:center;box-sizing:border-box}
.ft-pop{position:absolute;z-index:6;background:var(--popup-background);border:1px solid var(--popup-border);border-radius:var(--popup-radius);box-shadow:var(--shadow-popup);display:flex;flex-direction:column;overflow:hidden}
.ft-gchip{display:inline-flex;align-items:center;gap:5px;height:22px;padding:0 7px;margin:0 2px 0 4px;border-radius:var(--tab-radius);font-size:12px;font-weight:600;white-space:nowrap;flex:none;position:relative}
.ft-gchip .ft-gdot{width:9px;height:9px;border-radius:3px;flex:none}
.ft-gchip .ft-count{font-weight:400;color:var(--text-secondary);font-variant-numeric:tabular-nums}
.ft-gchip.is-hover{background:var(--tab-hover-background)}
.ft-gline{position:absolute;left:8px;right:8px;bottom:-4px;height:2px;border-radius:1px}
.ft-gframe{display:flex;align-items:center;height:32px;border-radius:9px;border:1.5px solid;margin:0 3px;padding-right:2px;box-sizing:border-box}
.ft-gpanel{width:268px;padding:12px;gap:10px;box-sizing:border-box}
.ft-swatches{display:flex;gap:7px}
.ft-sw{width:18px;height:18px;border-radius:50%;box-sizing:border-box;flex:none}
.ft-sw.is-on{box-shadow:0 0 0 2px var(--popup-background),0 0 0 3.5px var(--text-primary)}
.ft-gitems{display:flex;flex-direction:column;margin:0 -6px}
.ft-gitems .px-item{margin:0}
.ft-gap{flex:none;height:28px;width:120px;margin:0 var(--tab-spacing);border-radius:var(--tab-radius);background:var(--selection-active);position:relative}
.ft-lift{position:absolute;z-index:5;border-radius:var(--tab-radius);box-shadow:var(--shadow-popup);background:var(--tab-selected-background)}
.ft-md{padding:14px 20px;font-size:13px;line-height:19px;color:var(--text-primary);background:var(--editor-background);overflow:hidden;flex:1}
.ft-md h1{font-size:20px;line-height:26px;margin:0 0 8px;font-weight:700;padding-bottom:6px;border-bottom:1px solid var(--separator)}
.ft-md h2{font-size:15px;line-height:20px;margin:14px 0 6px;font-weight:600}
.ft-md p{margin:0 0 8px}
.ft-md ul{margin:0 0 8px;padding-left:20px}
.ft-md a{color:var(--text-link);text-decoration:none}
.ft-md code{font-family:var(--font-mono);font-size:12px;background:var(--inset-background);border-radius:3px;padding:0 4px}
.ft-md pre{font-family:var(--font-mono);font-size:12px;line-height:16px;background:var(--inset-background);border-radius:var(--control-radius);padding:8px 10px;margin:0 0 8px;white-space:pre}
.ft-md table{border-collapse:collapse;margin:0 0 8px;font-size:12px}
.ft-md th,.ft-md td{border:1px solid var(--separator);padding:3px 8px;text-align:left}
.ft-md th{font-weight:600;background:var(--inset-background)}
.ft-img{display:flex;align-items:center;gap:8px;border:1px dashed var(--text-disabled);border-radius:var(--control-radius);padding:6px 8px;font-size:11px;line-height:14px;color:var(--text-secondary);margin:0 0 8px}
.ft-img b{color:var(--text-primary);font-weight:600}
.ft-pic{height:48px;border-radius:var(--control-radius);margin:0 0 8px;background:linear-gradient(135deg,var(--selection-active),var(--inset-background));display:flex;align-items:flex-end;padding:4px 6px;font-size:11px;color:var(--text-secondary);box-sizing:border-box}
.ft-split{display:flex;flex:1;min-height:0}
.ft-split>*{flex:1;min-width:0}
.ft-split>*+*{border-left:1px solid var(--separator)}
.ft-mdicons{position:absolute;right:10px;top:38px;z-index:3;display:flex;gap:2px;padding:2px;border-radius:6px;background:var(--popup-background);border:1px solid var(--popup-border);box-shadow:var(--shadow-popup)}
.ft-findbar{display:flex;align-items:center;gap:6px;height:32px;padding:0 8px 0 12px;border-bottom:1px solid var(--separator);flex:none;background:var(--island-background)}
.ft-findbar .ad-field{flex:1;max-width:300px}
.ft-tog{height:20px;min-width:22px;padding:0 4px;box-sizing:border-box;border-radius:var(--control-radius);display:inline-flex;align-items:center;justify-content:center;font-family:var(--font-mono);font-size:11px;color:var(--text-muted)}
.ft-tog.is-on{background:var(--selection-active);color:var(--accent)}
.ft-matchcount{font-size:11px;color:var(--text-secondary);font-variant-numeric:tabular-nums;white-space:nowrap}
.ft-hit{background:var(--ft-search-match);border-radius:2px}
.ft-hit.is-current{background:var(--ft-search-current);box-shadow:0 0 0 1px var(--ft-search-current-border)}
.ad-root{--ft-search-match:#FCEBA4;--ft-search-current:#F9D669;--ft-search-current-border:#C99A00}
.ad-root[data-theme="dark"]{--ft-search-match:#2E4733;--ft-search-current:#3E6B45;--ft-search-current-border:#7FBF86}
.ft-res{display:flex;flex-direction:column;overflow:hidden}
.ft-file{display:flex;align-items:center;gap:6px;height:22px;padding:0 10px;font-size:12px;white-space:nowrap}
.ft-file b{font-weight:600}
.ft-file .ft-path{color:var(--text-secondary);font-size:11px;overflow:hidden;text-overflow:ellipsis}
.ft-file .ft-count{margin-left:auto;color:var(--text-secondary);font-size:11px;font-variant-numeric:tabular-nums}
.ft-line{display:flex;gap:10px;height:20px;align-items:center;padding:0 10px 0 30px;font-family:var(--font-mono);font-size:12px;white-space:pre;overflow:hidden;margin:0 4px;border-radius:var(--row-selection-radius)}
.ft-line .ft-ln{color:var(--editor-line-number);font-size:11px;width:28px;text-align:right;flex:none}
.ft-line.is-selected{background:var(--selection-active)}
.ft-pophead{display:flex;align-items:center;gap:8px;padding:8px 10px;border-bottom:1px solid var(--separator)}
.ft-pophead b{font-weight:600}
.ft-pophead .ft-scope{margin-left:auto;font-size:11px;color:var(--text-secondary)}
.ft-popfoot{display:flex;align-items:center;gap:8px;padding:6px 10px;border-top:1px solid var(--separator);font-size:11px;color:var(--text-secondary)}
.ft-popfoot kbd{font:inherit;color:var(--text-muted)}
.ft-note{font-size:11px;line-height:15px;color:var(--text-secondary);max-width:100%;white-space:normal}
"""

ICONS = {
    "play.fill": ["M5 3.2v9.6L12.6 8z"],
    "lock.open.fill": ["M4 7.5h8v6H4z", "M5.8 7.5V5a2.2 2.2 0 0 1 4.3-.6"],
    "exclamationmark.shield": ["M8 1.8l5 1.9v4c0 3.2-2.2 5.5-5 6.6-2.8-1.1-5-3.4-5-6.6v-4z", "M8 5v3.6", "M8 10.7v.1"],
    "bell": ["M4 11V7.2a4 4 0 0 1 8 0V11l1.2 1.4H2.8z", "M6.6 13.6a1.5 1.5 0 0 0 2.8 0"],
    "trash": X.EXTRA_ICONS["trash"],
    "arrow.up": ["M8 13V3M4 7l4-4 4 4"],
    "arrow.down": ["M8 3v10M4 9l4 4 4-4"],
    "doc.richtext": ["M4 2h6l3 3v9H4z", "M6 9.5l1.5-1.5 1.5 1.5 1.5-2 1 1.5", "M6 5.5h2"],
    "rectangle.split.2x1": ["M2 3h12v10H2z", "M8 3v10"],
    "chevron.left.forwardslash.chevron.right": ["M5.5 4.5L2 8l3.5 3.5", "M10.5 4.5L14 8l-3.5 3.5", "M9 3l-2 10"],
    "photo": ["M2.5 3.5h11v9h-11z", "M2.5 10.5l3-3 2.5 2.5 2-2 3.5 3.5", "M10.5 6.2h.01"],
    "clock.arrow.circlepath": ["M2.6 8a5.4 5.4 0 1 0 1.6-3.8", "M4.2 1.9v2.4h2.4", "M8 5.2V8l2 1.3"],
}


def ico(b, name, size=14, color=None):
    if name in ICONS:
        style = f' style="color:{color}"' if color else ""
        paths = "".join(f'<path d="{d}"/>' for d in ICONS[name])
        fill = ' fill="currentColor"' if name.endswith(".fill") else ' fill="none"'
        return (f'<svg class="px-ico" width="{size}" height="{size}" viewBox="0 0 16 16"{fill} stroke="currentColor" '
                f'stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"{style}>{paths}</svg>')
    return X.ico(b, name, size, color)


MARK_COLOURS = {"claude": "var(--px-claude)", "codex": "var(--px-codex)", "shell": "var(--px-shell)"}
MARKS = {"claude": "✳", "codex": "›", "shell": "$"}
GROUP_COLOURS = [("Grey", "var(--status-neutral)"), ("Blue", "var(--px-c6)"), ("Red", "var(--px-c1)"), ("Yellow", "var(--px-c3)"),
                 ("Green", "var(--px-c4)"), ("Pink", "var(--px-c8)"), ("Purple", "var(--px-c7)"), ("Teal", "var(--px-c5)"), ("Orange", "var(--px-c2)")]


# ---------- shared parts ----------

def themes(b, cards, height, width):
    """The same cards in the light theme, then the dark one."""
    out = ""
    for theme in ("light", "dark"):
        out += (f'<div class="ad-root ft-row" data-theme="{theme}" style="height: {height}px">'
                f'<span class="ft-theme">{theme}</span>{cards(b)}</div>')
    return f'<div class="ft-rows" style="width: {width}px; height: {2 * height}px; overflow: hidden">{out}</div>'


def card(caption, inner, width=None, height=None):
    style = (f"width: {width}px;" if width else "") + (f"height: {height}px;" if height else "")
    return f'<div class="ft-card" style="{style}"><p class="ft-cap">{caption}</p>{inner}</div>'


def island(inner, width, height=None, extra_style=""):
    h = f"height: {height}px;" if height else ""
    return f'<div class="ft-island" style="width: {width}px; {h} {extra_style}">{inner}</div>'


def agent_mark(agent, size=11, logo=False):
    if logo and agent in LOGOS:
        return f'<span class="ft-logo" style="width: {size}px; height: {size}px">{LOGOS[agent]}</span>'
    box = max(size, 14)
    return (f'<span class="ft-mark" style="font-size: {size}px; line-height: {box}px; width: {box}px; '
            f'color: {MARK_COLOURS[agent]}">{MARKS[agent]}</span>')


def tab(b, agent, title, state="idle", selected=False, unread=False, size=11, logo=False, extra="", hover=False, width=None, style=""):
    cls = "ad-tab" + (" is-selected" if selected else "") + (" is-hover" if hover else "")
    w = f"width: {width}px; min-width: 0;" if width else ""
    return (f'<span class="{cls}" style="{w}{style}">' + b.xi("StatusDot", state=state, unread=unread or None)
            + agent_mark(agent, size, logo) + extra + f'<span class="ad-tab-title">{esc(title)}</span>'
            + f'<span class="ad-tab-close">{ico(b, "xmark", 10)}</span></span>')


def tab_row_end(b, count=24):
    return (f'<span class="ft-plus">{ico(b, "plus", 13)}</span><span class="ft-end">{ico(b, "chevron.right", 11)}'
            f'<span class="ft-allbtn">{ico(b, "list.bullet", 12)}All {count}</span></span>')


def tab_row(b, tabs_html, end=True, count=24):
    return f'<div class="ft-tabrow">{tabs_html}{tab_row_end(b, count) if end else ""}</div>'


def term(lines):
    """Terminal lines: a list of (html, css class) or html strings."""
    out = ""
    for line in lines:
        html, cls = (line, "") if isinstance(line, str) else line
        out += f'<div class="ft-tl {cls}">{html}</div>'
    return f'<div class="ft-term">{out}</div>'


def t(text, cls=None, bold=False):
    style = ' style="font-weight: 700"' if bold else ""
    return f'<span class="{cls}"{style}>{esc(text)}</span>' if cls else (f"<b>{esc(text)}</b>" if bold else esc(text))


def pane_header(b, title, state, state_text, extra=""):
    return (f'<div class="ft-paneheader"><b>{esc(title)}</b>{extra}<span class="ad-secondary ad-muted">{esc(P.FOLDER)}</span>'
            f'<span style="margin-left: auto; display: flex; align-items: center; gap: 4px">' + b.xi("StatusDot", state=state)
            + f'<span class="ad-num">{esc(state_text)}</span></span></div>')


BOARDS = []


def board(file, title, group, note, w, h, css=""):
    """`css`: the board's own helmet styles, added to this board only."""
    def wrap(fn):
        BOARDS.append(dict(file=file, title=title, group=group, note=note, w=w, h=h, fn=fn, css=css))
        return fn
    return wrap


# ---------- F36 agent icons ----------

ICON_SIZES = [
    ("Now · mark 11 pt (for comparison)", 11, False),
    ("A · mark 17 pt", 17, False),
    ("B · colour logos 14 pt (as in the Usage island); the shell keeps $ at 15 pt (chosen)", 14, True),
    ("C · colour logos 18 pt; the shell's $ at 17 pt", 18, True),
]


def icon_tabs(b, size, logo):
    shell_size = (15 if size < 18 else 17) if logo else size
    tabs = (tab(b, "claude", "Checkout totals", "working", selected=True, size=size, logo=logo)
            + tab(b, "codex", "Fix flaky invoice test", "waiting", unread=True, size=size, logo=logo)
            + tab(b, "shell", "Dev server", "running", size=shell_size)
            + tab(b, "claude", "Price rounding", "finished", size=size, logo=logo)
            + tab(b, "codex", "Refund webhook", "idle", size=size, logo=logo, width=100))
    return island(tab_row(b, tabs), 900)


@board("Feature-Tab-Icons.dc.html", "F36 Agent icons in the tabs · three sizes", "icons",
       "F36 Larger agent icons in the session tabs — choose a size\n\n"
       "• Now: the marks ✳ (Claude Code), › (Codex), $ (shell) in SF Mono 11 pt, in their mark colours.\n"
       "• A: the same marks at 17 pt. SF Mono draws ✳ and › small, so they grow less than the number says.\n"
       "• B: the agents' colour logos at 14 pt, the ones the Usage island already uses (phase 16); the shell has no logo and keeps $ at 15 pt.\n"
       "• C: the logos at 18 pt, the largest that leaves the 28 pt tab its padding; a title loses about two letters.\n"
       "• In every size the tab keeps its 28 pt height and its widths (96–190 pt).\n\n"
       "The same size goes to the session popup's rows and the Attention island's rows, so a session looks the same everywhere. "
       "The status dot stays first and keeps its size: the state is still read from the dot, the agent from the icon.",
       w=960, h=2 * 330)
def _tab_icons(b):
    def cards(b):
        return '<div style="display: flex; flex-direction: column; gap: 12px">' + "".join(
            card(esc(caption), icon_tabs(b, size, logo)) for caption, size, logo in ICON_SIZES) + "</div>"
    return themes(b, cards, 330, 960)


# ---------- F31 Codex Full Access ----------

def session_menu(b, hover="Codex — Full Access"):
    items = [{"label": name, "hover": name == hover} for name in ("Shell", "Claude Code", "Codex", "Codex — Full Access")]
    return b.xi("Menu", sections=[{"title": "Shared folder", "items": items},
                                  {"title": "Worktrees", "items": [{"label": "Worktree · fix-cart (fix/cart)", "submenu": True}]},
                                  {"items": [{"label": "New Session in Worktree…"}]}])


def fa_tabs(b, variant):
    if variant == "A":
        extra = f'<span class="ft-fa" title="Full Access">{ico(b, "exclamationmark.shield", 13)}</span>'
    else:
        extra = '<span class="ft-chip k-warning">Full</span>'
    return (tab(b, "claude", "Checkout totals", "working")
            + tab(b, "codex", "Release notes", "waiting", unread=True, selected=True, extra=extra, width=190)
            + tab(b, "codex", "Fix flaky invoice test", "idle"))


@board("Feature-Full-Access.dc.html", "F31 Codex — Full Access · the menu item and the tab's mark", "access",
       "F31 Codex with Full Access for one tab (the user's decision of 2026-11-05)\n\n"
       "• \"+ Session\" gets one more item, Codex — Full Access, in the shared folder's section and in each worktree's submenu. Plain Codex starts as before.\n"
       "• The launch adds `--sandbox danger-full-access --ask-for-approval never` (Codex 0.166.0's own flags; the same as /permissions → Full Access). Never `--dangerously-bypass-…`. Only that tab; no project setting; nothing for Claude Code.\n"
       "• The tab is marked — choose A or B: A an amber shield after the agent's mark; B a small amber chip \"Full\". Both say it in the tooltip and in the pane header's chip \"Full Access · no sandbox, no approvals\", and VoiceOver reads \"Codex, Full Access\".\n"
       "• A resume (after a restart) keeps the tab's Full Access; New Run asks nothing new. The mark never goes away while the tab lives.",
       w=1500, h=2 * 330)
def _full_access(b):
    def cards(b):
        tip = ('<div class="ft-tip" style="left: 150px; top: 112px"><b>Release notes</b>\n'
               '<span class="ft-sub">Codex · Full Access: no sandbox, no approvals\nwaiting for your answer</span></div>')
        a = island(tab_row(b, fa_tabs(b, "A"), end=False) + tip
                   + pane_header(b, "Codex · Release notes", "waiting", "waiting",
                                 extra='<span class="ft-chip k-warning">Full Access · no sandbox, no approvals</span>')
                   + '<div style="height: 120px"></div>', 560, 240)
        bb = island(tab_row(b, fa_tabs(b, "B"), end=False)
                    + pane_header(b, "Codex · Release notes", "waiting", "waiting",
                                  extra='<span class="ft-chip k-warning">Full Access · no sandbox, no approvals</span>')
                    + '<div style="height: 120px"></div>', 560, 240)
        return (card('"+ Session"', session_menu(b), 250) + card("A · a shield after the mark <em>(chosen)</em>", a)
                + card("B · a chip in the tab", bb))
    return themes(b, cards, 330, 1500)


# ---------- F26 the play button ----------

CMD_LINES = [
    t("● ", "t2") + "The migration needs the tenant password.",
    t("  ") + "Run it yourself in this prompt:",
    "",
]
CMD = "! php artisan migrate --database=tenant"
CMD2 = "  --seed --force"


def suggestion(b, state="on", hover=False, end=False):
    cls = "ft-play" + ("" if state == "on" else " is-off") + (" is-hover" if hover else "") + (" is-end" if end else "")
    button = f'<span class="{cls}">{ico(b, "play.fill", 9)}</span>'
    first = (t("  ") + t(CMD, "t4")) if end else (button + t("  ") + t(CMD, "t4"))
    second = t(CMD2, "t4") + (button if end else "")
    return [(first, "is-cmd" if hover else ""), (second, "is-cmd" if hover else "")]


PROMPT = ["", t("─" * 70, "t8"), t("> ", "t8") + '<span style="background: var(--terminal-cursor)"> </span>', t("─" * 70, "t8")]
WORKING = ["", t("✻ Writing the tenant seeder… ", "t5") + t("(1m 04s · esc to interrupt)", "t8")]
PERMISSION = ["", t("  Allow command?", bold=True), t("  $ ", "t8") + "vendor/bin/phpunit tests/Tenant", t("  ▌ ", "t3") + t("1. Yes", bold=True) + "   2. No"]


def run_card(b, caption, state, tail, pop="", hover=False, end=False, width=520, height=290):
    lines = CMD_LINES + suggestion(b, state, hover, end) + tail
    return card(caption, island(term(lines) + pop, width, height))


@board("Feature-Run-Command.dc.html", "F26 A suggested command · the play button and its states", "run",
       "F26 Run a command an agent suggests with ! (the user's request of 2026-11-05 and the plan's defaults)\n\n"
       "• AIDesk finds a command that starts with \"! \" in what the session shows, Claude Code's way of saying \"run this yourself\" (Codex too, if its output has the same form).\n"
       "• A: a play button in the terminal's left margin, on the command's first line (the user's words: \"left of the command\"). B: the button after the command's last line instead.\n"
       "• It works only while the agent waits for your input. While it works or waits for a permission, the button is greyed and its tooltip says why; it never acts on its own.\n"
       "• Hover shows the whole command as it will be typed: one line, the soft wraps joined, a \"\\\" continuation kept as one command, control and escape characters dropped. The click types it into the prompt and presses Return; nothing else.\n"
       "• The keyboard: none in this phase (a click only), so a key press can never run a command by accident.",
       w=1700, h=2 * 370)
def _run_command(b):
    def cards(b):
        pop = ('<div class="ft-runpop" style="left: 30px; top: 128px; width: 470px"><b>Run in Claude Code\'s prompt</b>'
               f'<code>{esc(CMD + " --seed --force")}</code>'
               '<span class="ft-sub">Typed as one line and run with Return, only when you click. The agent waits for your input.</span></div>')
        off_tip = ('<div class="ft-tip" style="left: 30px; top: 170px"><b>Not now</b>\n<span class="ft-sub">Claude Code is working. The command\ncan run when it waits for your input.</span></div>')
        perm_tip = ('<div class="ft-tip" style="left: 30px; top: 170px"><b>Not now</b>\n<span class="ft-sub">Claude Code waits for a permission.\nAnswer it first.</span></div>')
        return (run_card(b, "A · waiting for input: the button on, hover shows the command <em>(chosen)</em>", "on", PROMPT, pop, hover=True, width=560)
                + run_card(b, "A · working: off, with the reason", "off", WORKING, off_tip, width=360)
                + run_card(b, "A · waiting for a permission: off", "off", PERMISSION, perm_tip, width=360)
                + run_card(b, "B · the button after the command", "on", PROMPT, end=True, width=360))
    return themes(b, cards, 370, 1700)


# ---------- F28 the notification history ----------

NOTICES = [
    ("Fix flaky invoice test", "lumen-shop · Codex needs permission", "14:21", False),
    ("Docs search", "orbit-docs · Claude Code finished", "14:02", False),
    ("Schema check", "harbor-api · Claude Code waits for an answer", "13:47", False),
    ("Refund webhook", "lumen-shop · Codex finished", "12:15", True),
    ("Theme tokens", "quill-cms · Claude Code's turn failed", "11:02", True),
]


def notice_rows(b, hover=0, limit=5):
    out = ""
    for i, (title, detail, time, gone) in enumerate(NOTICES[:limit]):
        cls = "ft-nrow" + (" is-hover" if i == hover else "") + (" is-gone" if gone else "")
        d = detail + (" · closed" if gone else "")
        out += (f'<div class="{cls}"><span class="ft-ico">{ico(b, "bell", 13)}</span><span class="ft-t">{esc(title)}</span>'
                f'<span class="ft-time">{esc(time)}</span><span class="ft-d">{esc(d)}</span></div>')
    return out


def attention_rows(b):
    return (b.xi("ListRow", title="Fix flaky invoice test", detail="lumen-shop › fix-cart · needs permission", end="14:21", dot="waiting")
            + b.xi("ListRow", title="Docs search", detail="orbit-docs · task finished", end="14:02", dot="finished"))


@board("Feature-Notification-History.dc.html", "F28 The last 20 notifications: a history button after Attention", "notices",
       "F28 The notification history (the plan's defaults: the last 20, kept across restarts, a click opens the session, Clear)\n\n"
       "The user's choice of 2026-11-06: a history button right after \"Attention\" and its count; a click opens the list as a popup "
       "(A, a switch in the header; B, a bell at the header's end; C, a folded section, were offered and not taken).\n\n"
       "• The button is always there, also when nothing needs you; its tooltip says \"Notification History\". Esc or a click outside closes the popup.\n"
       "• The popup lists the last 20, newest first; a click on a row opens the session and closes the popup; Clear History at the bottom asks nothing and removes only the list.\n"
       "• It keeps only what the macOS notification itself showed: the agent and why (its title), \"<session> · <project>\" (its body), its time and its session. No agent output. A row shows the session first, then the project and why.\n"
       "• A row of a session that was closed or deleted since says \"closed\"; its click opens the session's history.\n"
       "• Empty: \"No notifications yet\".",
       w=1180, h=2 * 360)
def _notification_history(b):
    def header(on=False, count="2"):
        cls = "ft-iconbtn" + (" is-on" if on else "")
        return (f'<div class="ft-sect">Attention<span class="ft-count">{count}</span>'
                f'<span class="{cls}" style="margin-left: 2px">{ico(b, "clock.arrow.circlepath", 13)}</span></div>')

    def popup(rows, left, top, foot=True):
        tail = ('<div class="ft-popfoot">Last 20 notifications<span class="ft-link" style="margin-left: auto">Clear History</span></div>'
                if foot else "")
        return (f'<div class="ft-pop" style="left: {left}px; top: {top}px; width: 290px">'
                f'<div class="ft-pophead"><b>Notification History</b></div>{rows}{tail}</div>')

    def cards(b):
        tip = '<div class="ft-tip" style="left: 70px; top: 60px">Notification History</div>'
        closed = (f'<div style="position: relative; width: 240px; height: 290px">'
                  + island(header() + f'<div class="ft-list">{attention_rows(b)}</div>', 240, 290) + tip + "</div>")
        opened = (f'<div style="position: relative; width: 510px; height: 290px">'
                  + island(header(on=True) + f'<div class="ft-list">{attention_rows(b)}</div>', 240, 290)
                  + popup(f'<div class="ft-list">{notice_rows(b, hover=1)}</div>', 84, 30) + "</div>")
        empty_rows = '<div style="padding: 18px 12px; color: var(--text-secondary); text-align: center">No notifications yet</div>'
        empty = (f'<div style="position: relative; width: 300px; height: 290px">'
                 + island(header(on=True, count="") + '<div style="padding: 10px 12px; color: var(--text-secondary)">Nothing needs you</div>', 240, 290)
                 + popup(empty_rows, 8, 30, foot=False) + "</div>")
        return (card("Closed: the button after Attention, its tooltip", closed, 240)
                + card("Open: the last 20, a click opens the session", opened, 510)
                + card("Empty", empty, 300))
    return themes(b, cards, 360, 1180)


# ---------- F29 tab groups ----------

def gdot(colour):
    return f'<span class="ft-gdot" style="background: {colour}"></span>'


def group_chip(b, name, colour, count=None, waiting=False, hover=False, line=True):
    cnt = f'<span class="ft-count">{count}</span>' if count else ""
    wait = b.xi("StatusDot", state="waiting", unread=True) if waiting else ""
    ln = f'<span class="ft-gline" style="background: {colour}; left: 4px; right: 4px"></span>' if line and not count else ""
    return f'<span class="ft-gchip{" is-hover" if hover else ""}">{gdot(colour)}{esc(name)}{cnt}{wait}{ln}</span>'


def grouped(b, colour, tabs_html):
    """A group's tabs with the coloured line under them (variant A)."""
    return (f'<span style="display: inline-flex; align-items: center; position: relative">{tabs_html}'
            f'<span class="ft-gline" style="background: {colour}"></span></span>')


BLUE, GREEN = "var(--px-c6)", "var(--px-c4)"


def strip_a(b, hover_chip=False):
    api = grouped(b, BLUE, tab(b, "claude", "Checkout totals", "working", selected=True, width=168)
                  + tab(b, "codex", "Refund webhook", "idle", width=150))
    return tab_row(b, group_chip(b, "API", BLUE, hover=hover_chip) + api
                   + group_chip(b, "Docs", GREEN, count=3, waiting=True)
                   + tab(b, "shell", "Dev server", "running", width=124))


def strip_b(b):
    api = (f'<span class="ft-gframe" style="border-color: {BLUE}">' + group_chip(b, "API", BLUE, line=False)
           + tab(b, "claude", "Checkout totals", "working", selected=True, width=160) + tab(b, "codex", "Refund webhook", "idle", width=140) + "</span>")
    docs = f'<span class="ft-gframe" style="border-color: {GREEN}">' + group_chip(b, "Docs", GREEN, count=3, waiting=True) + "</span>"
    return tab_row(b, api + docs + tab(b, "shell", "Dev server", "running", width=110))


@board("Feature-Tab-Groups.dc.html", "F29.1 Tab groups · the strip, a collapsed group with a waiting agent", "groups",
       "F29 Tab groups as in Chrome (the user's decision of 2026-11-05, without \"move the group to a new window\")\n\n"
       "• A group is a name and one of nine colours (grey, blue, red, yellow, green, pink, purple, teal, orange: the marks' colours and the neutral grey). Its chip stands before its tabs.\n"
       "• Choose the look: A a coloured square in the chip and a 2 pt line in the group's colour under its tabs (as Chrome); B a frame in the group's colour around the chip and its tabs.\n"
       "• A click on the chip collapses or expands the group. Collapsed, the chip says how many tabs it holds and shows the most urgent state in it: an agent waiting or a finished one keeps its dot with the ring, so a collapsed group never hides that an agent waits. Its tooltip lists the tabs.\n"
       "• A shown tab is never inside a collapsed group: choosing one (Cmd+1…9, the popup, Attention) expands its group.\n"
       "• Groups are per project, kept across restarts with their name, colour, order and fold.",
       w=1460, h=2 * 270)
def _tab_groups(b):
    def cards(b):
        tip = ('<div class="ft-tip" style="left: 360px; top: 40px"><b>Docs · 3 tabs</b>\n'
               '<span class="ft-sub">Release notes — waiting for your answer\nREADME pass — finished\nChangelog — idle</span></div>')
        return (card("A · a square in the chip, a line under the tabs <em>(chosen)</em>", island(strip_a(b) + tip + '<div style="height: 150px"></div>', 700, 190))
                + card("B · a frame around the group", island(strip_b(b) + '<div style="height: 150px"></div>', 700, 190)))
    return themes(b, cards, 270, 1460)


def swatches(selected=1):
    return '<div class="ft-swatches">' + "".join(
        f'<span class="ft-sw{" is-on" if i == selected else ""}" style="background: {c}" title="{n}"></span>' for i, (n, c) in enumerate(GROUP_COLOURS)) + "</div>"


@board("Feature-Tab-Group-Menu.dc.html", "F29.2 A group's menu, the tab's menu, dragging into a group, closing a group", "groups",
       "F29 The group's actions\n\n"
       "• A right click (or Control-click) on the chip opens its panel: the name field (focused, Return keeps it), the nine colours, then New Session in Group, Collapse Group, Ungroup, Close Group…\n"
       "• A tab's menu: Add Tab to Group ▸ New Group / the project's groups, and Remove from Group. New Group makes \"Group 1\" in the next colour and opens its panel to name it.\n"
       "• Dragging (phase 16's tab drag): a tab dropped between a group's tabs joins it; dropped outside, it leaves; the gap shows where. Onto a collapsed chip: joins it at the end.\n"
       "• Close Group… asks as closing sessions does: \"2 sessions in API run. Closing stops them and moves them to History.\" Close Group / Cancel; with nothing running, it closes without asking. Ungroup keeps every tab.\n"
       "• The keyboard and the menu bar: Session → Add Tab to New Group (⇧⌘G) and Collapse / Expand Group (⌥⌘G); VoiceOver has the same actions on a tab.",
       w=1760, h=2 * 360)
def _tab_group_menu(b):
    def cards(b):
        items = (X.pop_item(b, "New Session in Group", chev=True) + X.pop_item(b, "Collapse Group", kbd="⌥⌘G")
                 + X.pop_item(b, "Ungroup") + '<div class="px-sep"></div>' + X.pop_item(b, "Close Group…", hover=True))
        panel = (f'<div class="ft-pop ft-gpanel" style="position: static">'
                 + b.xi("Field", value="API", focused=True)
                 + swatches(1) + f'<div class="ft-gitems">{items}</div></div>')
        menu = b.xi("Menu", sections=[{"items": [{"label": "Rename…"}, {"label": "Stop"}]},
                                      {"items": [{"label": "Add Tab to Group", "submenu": True, "hover": True}, {"label": "Remove from Group", "disabled": True}]},
                                      {"items": [{"label": "Move Tab Left", "shortcut": "⇧⌥⌘["}, {"label": "Move Tab Right", "shortcut": "⇧⌥⌘]"}]}])
        sub = b.xi("Menu", sections=[{"items": [{"label": "New Group", "shortcut": "⇧⌘G", "hover": True}]},
                                     {"items": [{"label": "API"}, {"label": "Docs"}]}])
        drag = (tab_row(b, group_chip(b, "API", BLUE)
                        + grouped(b, BLUE, tab(b, "claude", "Checkout totals", "working", selected=True, width=160)
                                  + '<span class="ft-gap"></span>' + tab(b, "codex", "Refund webhook", "idle", width=150))
                        + tab(b, "claude", "Price rounding", "finished", width=140), end=False)
                + '<div class="ft-lift" style="left: 330px; top: 30px">' + tab(b, "shell", "Dev server", "running", selected=True, width=120) + "</div>"
                + '<div style="height: 90px"></div>')
        dialog = b.xi("Dialog", title="Close the group “API”?", icon="terminal",
                      message="2 sessions in API run. Closing stops them and moves them to History.",
                      buttons=[{"label": "Close Group", "prominent": True}, {"label": "Cancel"}])
        return (card("The chip's panel", panel, 268) + card("The tab's menu", '<div style="display: flex; gap: 4px; align-items: flex-start">'
                                                             + menu + f'<div style="margin-top: 44px">{sub}</div></div>', 470)
                + card("Dragging a tab into a group", island(drag, 600, 130), 600) + card("Close Group…", dialog, 270))
    return themes(b, cards, 360, 1760)



# ---------- F29.3 the selected tab of a group (after build 11) ----------

PINK = "var(--px-c8)"
SELECTED_CSS = (
    '.ft-gbox{position:relative;display:inline-flex;align-items:center;height:var(--tab-row-height);flex:none;align-self:stretch}\n'
    '.ft-gbox .ad-tab{position:relative;z-index:1}\n'
    '.ft-gsvg{position:absolute;left:0;top:0;pointer-events:none;z-index:2;overflow:visible}\n'
    '.ft-gl{display:inline-flex;align-items:center;justify-content:center;box-sizing:border-box;height:18px;min-width:18px;margin:0 4px;padding:0 6px;border-radius:var(--tab-radius);font-size:11px;line-height:14px;font-weight:600;color:var(--tab-group-chip-text);white-space:nowrap;flex:none}\n'
)
ROW_H, TAB_TOP, TAB_BOTTOM, R = 36, 4, 32, 6


def gchip(name, colour, width):
    """Chrome's chip as built in build 11: a label filled with the colour."""
    return (f'<span class="ft-gl" style="background: {colour}; width: {width}px">{esc(name)}</span>')


def selected_group(b, variant, name, colour, chip_w, tabs):
    """A group drawn with one SVG for its line and the selected tab's outline.

    `tabs` is a list of (agent, title, state, width, selected). Variants:
    now: build 11 — a closed 2 pt outline and the line just below the tab;
    A: Chrome — the selected tab reaches the row's bottom, its outline is open
       there and turns into the line with rounded feet, no separator under it;
    B: the same open outline on the tab's own height, the line at its bottom;
    C: no outline, the selected tab tinted with the colour, the line under it."""
    x = chip_w + 8
    spans = []
    html = gchip(name, colour, chip_w)
    for agent, title, state, width, selected in tabs:
        left, right = x + 4, x + 4 + width
        style = ""
        if selected:
            if variant == "now":
                style = f"border: 2px solid {colour};"
            elif variant == "A":
                style = (f"background: var(--island-background); border-color: transparent; height: {ROW_H - TAB_TOP}px; "
                         f"align-self: flex-start; margin-top: {TAB_TOP}px; padding-bottom: {TAB_TOP}px; "
                         "border-radius: var(--tab-radius) var(--tab-radius) 0 0;")
            elif variant == "B":
                style = "background: var(--island-background); border-color: transparent;"
            elif variant == "C":
                style = f"background: color-mix(in srgb, {colour} 16%, transparent); border-color: transparent;"
        html += tab(b, agent, title, state, selected=selected, width=width, style=style)
        spans.append((left, right, selected))
        x += width + 8
    total = x
    start, end = 4, spans[-1][1]
    line_y = {"now": TAB_BOTTOM + 1, "A": ROW_H - 1, "B": TAB_BOTTOM - 1, "C": TAB_BOTTOM + 1}[variant]
    sel = next(((l, r) for l, r, s in spans if s), None)
    if sel and variant in ("A", "B"):
        l, r = sel[0] + 1, sel[1] - 1
        top = TAB_TOP + 1
        d = (f"M {start + 1} {line_y} L {l - R} {line_y} Q {l} {line_y} {l} {line_y - R} L {l} {top + R} "
             f"Q {l} {top} {l + R} {top} L {r - R} {top} Q {r} {top} {r} {top + R} L {r} {line_y - R} "
             f"Q {r} {line_y} {r + R} {line_y} L {end - 1} {line_y}")
    else:
        d = f"M {start + 1} {line_y} L {end - 1} {line_y}"
    mask = ""
    if sel and variant == "A":
        mask = (f'<rect x="{sel[0] + 2}" y="{ROW_H - 2}" width="{sel[1] - sel[0] - 4}" height="3" '
                f'style="fill: var(--island-background)"/>')
    svg = (f'<svg class="ft-gsvg" width="{total}" height="{ROW_H + 1}" viewBox="0 0 {total} {ROW_H + 1}">{mask}'
           f'<path d="{d}" style="fill: none; stroke: {colour}; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round"/></svg>')
    return f'<span class="ft-gbox" style="width: {total}px">{html}{svg}</span>'


def selected_strip(b, variant):
    api = selected_group(b, variant, "API", BLUE, 40, [("claude", "Checkout totals", "working", 168, True),
                                                       ("codex", "Refund webhook", "idle", 150, False)])
    pink = selected_group(b, variant, "", PINK, 18, [("claude", "Проверка main на iPhone", "idle", 170, False),
                                                     ("claude", "Claude Code", "finished", 130, False)])
    row = tab_row(b, api + pink + tab(b, "shell", "Dev server", "running", width=118))
    return island(row + pane_header(b, "Claude Code · Checkout totals", "working", "working · 3m 12s")
                  + '<div style="height: 34px"></div>', 1060)


SELECTED_VARIANTS = [
    ("now", "Now · build 11: a closed 2 pt outline in the colour, the line just below the tab"),
    ("A", "A · as Chrome: the tab reaches the row's bottom, its outline opens into the line with rounded feet, the tab joins the pane below"),
    ("B", "B · Chrome's open outline on the tab's own height: the line runs along the tabs' bottom and goes round the selected one <em>(chosen, build 12)</em>"),
    ("C", "C · no outline: the selected tab is tinted with the group's colour and sits on the line"),
]


@board("Feature-Tab-Group-Selected.dc.html", "F29.3 The selected tab of a group · after the look at build 11", "groups",
       "F29 The selected tab of a group — choose its look (the user's request of 2026-11-07: \"мне нравится, но не до конца нравится как выглядит выбранная вкладка в группе\")\n\n"
       "• Now (build 11): the chip filled with the colour, one 2 pt line under the group, the selected tab closed in a 2 pt outline of the colour; the outline's bottom and the line run one under the other.\n"
       "• A: Chrome's own shape. The selected tab is 4 pt taller, down to the row's bottom; its outline is open at the bottom and bends into the group's line with rounded feet; under it the row's separator is gone, so the tab flows into the pane header. The line runs at the row's bottom for the whole group.\n"
       "• B: the same open outline with feet, but the tabs keep their 28 pt height: the line runs along the tabs' bottom edge and goes up round the selected one. No change to the row's separator.\n"
       "• C: no outline at all: the selected tab is filled with the group's colour at 16 % and sits on the line; the closest to how an unselected group looks.\n"
       "• In every variant the chip, the colours and a group without a selected tab stay as in build 11; an ungrouped selected tab keeps the usual blue pill.",
       w=1140, h=2 * 640, css=SELECTED_CSS)
def _tab_group_selected(b):
    def cards(b):
        return ('<div style="display: flex; flex-direction: column; gap: 14px">'
                + "".join(card(caption, selected_strip(b, v)) for v, caption in SELECTED_VARIANTS) + "</div>")
    return themes(b, cards, 640, 1140)


# ---------- F32 Markdown ----------

MD_SOURCE = [
    [P.seg("# Lumen Shop", "heading")],
    [],
    ["Checkout and cart for the ", P.seg("[Lumen](https://lumen.example)", "link"), " stores."],
    [],
    [P.seg("## Setup", "heading")],
    [],
    ["- PHP 8.3 and Composer"],
    ["- ", P.seg("`composer install`", "string")],
    ["- ", P.seg("`php artisan migrate`", "string")],
    [],
    [P.seg("| Command | What |", "")],
    [P.seg("|---|---|", "comment")],
    ["| ", P.seg("`make test`", "string"), " | The unit tests |"],
    [],
    [P.seg("![Checkout](docs/checkout.png)", "link")],
    [P.seg("![Build](https://img.shields.io/badge/build-passing-green)", "link")],
]

MD_PREVIEW = """<div class="ft-md"><h1>Lumen Shop</h1><p>Checkout and cart for the <a>Lumen</a> stores.</p><h2>Setup</h2>
<ul><li>PHP 8.3 and Composer</li><li><code>composer install</code></li><li><code>php artisan migrate</code></li></ul>
<table><tr><th>Command</th><th>What</th></tr><tr><td><code>make test</code></td><td>The unit tests</td></tr></table>
<div class="ft-pic">docs/checkout.png</div>
<div class="ft-img">{photo}<span><b>Not loaded:</b> an image from the internet · img.shields.io<br>AIDesk never loads a remote image on its own.</span></div></div>"""


def md_bar(b, mode, variant="A"):
    seg = b.xi("SegmentedControl", label="Markdown view", options=["Code", "Split", "Preview"], value=mode) if variant == "A" else ""
    return (f'<div class="ad-editorbar"><span class="ad-secondary ad-muted ad-trunc">README.md · ~/work/lumen-shop</span>'
            f'<span class="ad-spacer"></span><span style="width: 190px">{seg}</span></div>')


def md_editor(b, mode, width, height, variant="A"):
    code = b.xi("CodeView", lines=MD_SOURCE, style={"flex": 1})
    preview = MD_PREVIEW.replace("{photo}", ico(b, "photo", 16))
    body = {0: code, 1: f'<div class="ft-split"><div style="display: flex">{code}</div>{preview}</div>', 2: preview}[mode]
    tabs = tab_row(b, '<span class="ad-tab is-selected" style="min-width: 0">' + ico(b, "doc.text", 13, "var(--px-md)")
                   + '<span class="ad-tab-title">README.md</span></span>', end=False)
    icons = ""
    if variant == "B":
        icons = (f'<div class="ft-mdicons"><span class="ft-iconbtn">{ico(b, "chevron.left.forwardslash.chevron.right", 13)}</span>'
                 f'<span class="ft-iconbtn is-on">{ico(b, "rectangle.split.2x1", 13)}</span><span class="ft-iconbtn">{ico(b, "eye", 13)}</span></div>')
    return island(tabs + md_bar(b, mode, variant) + icons + f'<div style="flex: 1; display: flex; flex-direction: column; min-height: 0">{body}</div>', width, height)


@board("Feature-Markdown.dc.html", "F32 Markdown · Code / Split / Preview", "markdown",
       "F32 Viewing .md files as in PhpStorm (the user's decision of 2026-11-05)\n\n"
       "• A .md file has three views: Code (the editor as now), Split (the editor and the preview side by side, the preview following the editor's scroll), Preview. Choose where the switch sits: A a native segmented control in the editor's path bar; B three icons over the text's top right corner, as PhpStorm.\n"
       "• Split is the default for a file opened the first time; the view is kept per file across restarts.\n"
       "• The preview shows headings, lists, tables, code blocks, links and images from the project. It never loads anything from the internet on its own: a remote image is a box naming its host. A link to a web page opens in the browser on a click; a link to a project file opens it in the editor; anything else is refused with the reason (SECURITY.md).\n"
       "• The preview is read-only and redrawn after an edit is saved as you type; nothing runs in it (no scripts, no HTML from the file).",
       w=1780, h=2 * 510)
def _markdown(b):
    def cards(b):
        return (card("A · Code", md_editor(b, 0, 420, 450), 420)
                + card("A · Split <em>(chosen: the switch in the path bar)</em>", md_editor(b, 1, 760, 450), 760)
                + card("A · Preview", md_editor(b, 2, 520, 450), 520))
    return themes(b, cards, 510, 1780)


@board("Feature-Markdown-B.dc.html", "F32 Markdown · B: the view icons over the text", "markdown",
       "F32 Variant B: the three view icons float over the text's top right corner, as in PhpStorm; the path bar stays as it is. "
       "Quieter, but the icons cover the end of a long line and are smaller targets.", w=820, h=2 * 510)
def _markdown_b(b):
    def cards(b):
        return card("B · Split", md_editor(b, 1, 760, 450, "B"), 760)
    return themes(b, cards, 510, 820)


# ---------- F33 search ----------

def hit(text, current=False):
    return f'<span class="ft-hit{" is-current" if current else ""}">{esc(text)}</span>'


FIND_LINES = [
    ['<span class="sx-keyword">final class</span> Totals'],
    ["{"],
    ['    <span class="sx-doc-comment">/** The cart total, ', hit("rounded"), ' with the cart currency. */</span>'],
    ['    <span class="sx-keyword">public function</span> <span class="sx-function">total</span>(): Money'],
    ["    {"],
    ['        $sum = $this-&gt;<span class="sx-property">subtotal</span>() - $this-&gt;<span class="sx-property">discount</span>();'],
    ['        <span class="sx-comment">// keep the ', hit("rounding", True), ' of the currency, not two decimals</span>'],
    ['        <span class="sx-keyword">return</span> Money::', hit("round"), '($sum, $this-&gt;<span class="sx-property">currency</span>);'],
    ["    }"],
]


def code_html(lines, start=12, caret=None):
    out = ""
    for i, parts in enumerate(lines):
        n = start + i
        out += (f'<div class="ad-code-line{" is-caret" if n == caret else ""}"><span class="ad-code-num">{n}</span>'
                f'<span>{"".join(parts)}</span></div>')
    return f'<div class="ad-code" style="flex: 1">{out}</div>'


def toggles(regex_on=False):
    return (f'<span class="ft-tog" title="Match Case">Aa</span><span class="ft-tog" title="Words">W</span>'
            f'<span class="ft-tog{" is-on" if regex_on else ""}" title="Regex">.*</span>')


def find_bar(b, query="round", count="2 of 3"):
    return (f'<div class="ft-findbar">' + b.xi("Field", search=True, value=query, focused=True) + toggles()
            + f'<span class="ft-matchcount">{count}</span><span class="ft-iconbtn">{ico(b, "arrow.up", 12)}</span>'
            f'<span class="ft-iconbtn">{ico(b, "arrow.down", 12)}</span><span style="margin-left: auto" class="ad-native">'
            + b.xi("Button", "Done", small=True) + "</span></div>")


RESULTS = [
    ("Totals.php", "src/Cart", 3, [(18, "        // keep the ", "rounding", " of the currency"), (19, "        return Money::", "round", "($sum, $this->currency);")]),
    ("Coupon.php", "src/Cart", 2, [(41, "        return Money::", "round", "($off, $currency);")]),
    ("Money.php", "src/Money", 6, [(22, "    public static function ", "round", "(float $v, Currency $c): self"),
                                   (37, "        // banker's ", "rounding", " for JPY")]),
    ("RoundingTest.php", "tests/Money", 12, [(14, "    public function test", "Round", "sHalfUp(): void")]),
]


def result_rows(b, selected=(0, 1)):
    out = ""
    for fi, (name, path, count, lines) in enumerate(RESULTS):
        out += (f'<div class="ft-file">{ico(b, "doc", 12, "var(--px-php)")}<b>{esc(name)}</b><span class="ft-path">{esc(path)}</span>'
                f'<span class="ft-count">{count}</span></div>')
        for li, (n, before, match, after) in enumerate(lines):
            sel = " is-selected" if (fi, li) == selected else ""
            out += (f'<div class="ft-line{sel}"><span class="ft-ln">{n}</span><span>{esc(before)}{hit(match)}{esc(after)}</span></div>')
    return out


def find_in_files(b, width=760, height=520):
    head = (f'<div class="ft-pophead"><b>Find in Files</b><span class="ft-scope">lumen-shop · Shared folder · ~/work/lumen-shop</span></div>'
            f'<div class="ft-findbar" style="border-bottom: 1px solid var(--separator)">' + b.xi("Field", search=True, value="round", focused=True)
            + toggles() + '<span class="ft-matchcount">23 matches in 6 files</span></div>')
    preview = ('<div style="border-top: 1px solid var(--separator); display: flex; flex-direction: column; height: 170px">'
               '<div class="ft-file" style="height: 24px"><b>Totals.php</b><span class="ft-path">src/Cart/Totals.php</span></div>'
               + code_html(FIND_LINES[2:8], start=15, caret=19) + "</div>")
    foot = ('<div class="ft-popfoot">vendor, node_modules and ignored files skipped<span style="margin-left: auto">'
            '<kbd>↩</kbd> Open in Editor   <kbd>⌘↩</kbd> Keep Open</span></div>')
    return (f'<div class="ft-pop" style="position: static; width: {width}px; height: {height}px">{head}'
            f'<div class="ft-res" style="flex: 1; padding: 4px 0">{result_rows(b)}</div>{preview}{foot}</div>')


@board("Feature-Find.dc.html", "F33.1 Cmd+F in the file · Shift+Cmd+F in all files", "search",
       "F33 Search as in PhpStorm (the plan's defaults; no replace in this phase)\n\n"
       "• Cmd+F in the editor: a find bar under the path bar — the field, Match Case / Words / Regex, \"2 of 3\", previous / next (⇧↩ / ↩, ⌘G / ⇧⌘G), Done or Esc. Every match is marked; the current one stronger. The same bar over the terminal when the terminal has focus (its output and scrollback).\n"
       "• Shift+Cmd+F: Find in Files over the shown workspace (the shared folder or the worktree): the same three options, results grouped by file with their lines, a preview of the chosen line under them. Return opens the file at that line and closes the popup; Cmd+Return opens it and keeps the popup.\n"
       "• It searches off the main thread, starts 250 ms after typing stops, stops at a new query or Esc, skips generated and Git-ignored folders and files above 10 MB or binary; at 2000 matches it stops and says so.\n"
       "• Tokens search-match (every match), search-match-current and search-match-border (the current one), in both themes; contrast.py checks them with the editor's text.",
       w=1480, h=2 * 600)
def _find(b):
    def cards(b):
        editor = island(tab_row(b, '<span class="ad-tab is-selected" style="min-width: 0">' + ico(b, "doc", 13, "var(--px-php)")
                                + '<span class="ad-tab-title">Totals.php</span></span>', end=False)
                        + '<div class="ad-editorbar"><span class="ad-secondary ad-muted">src/Cart/Totals.php</span></div>'
                        + find_bar(b) + code_html(FIND_LINES, caret=18), 600, 330)
        return (card("Cmd+F · find in the file", editor, 600) + card("Shift+Cmd+F · Find in Files (a popup over the window) <em>(chosen)</em>", find_in_files(b), 760))
    return themes(b, cards, 600, 1480)


@board("Feature-Find-Panel.dc.html", "F33.2 Find in Files · B: in the side panel · Go to File", "search",
       "F33 Choose where Find in Files lives: A a popup over the window, as PhpStorm's (previous board, chosen on 2026-11-06: it does not take the side panel's room and closes after the jump); "
       "B a Search tab in the side panel, its results staying while you work through them.\n\n"
       "Shift+Cmd+O Go to File is Find File (Cmd+P) under its PhpStorm shortcut: one popup, both shortcuts, the names of the shown workspace.",
       w=1120, h=2 * 560)
def _find_panel(b):
    def cards(b):
        seg = b.xi("SegmentedControl", label="Side panel", options=["Files", "Changes", "Search", "Timeline"], value=2)
        panel = island(f'<div style="padding: 10px 10px 6px">{seg}</div>'
                       f'<div style="padding: 0 10px 6px">' + b.xi("Field", search=True, value="round", focused=True) + "</div>"
                       f'<div style="display: flex; gap: 2px; padding: 0 10px 6px">{toggles()}<span class="ft-matchcount" style="margin-left: auto">23 in 6 files</span></div>'
                       f'<div class="ft-res">{result_rows(b)}</div>', 300, 480)
        rows = "".join(b.xi("ListRow", icon="doc", title=n, detail=d) for n, d in
                       (("Totals.php", "src/Cart"), ("TotalsTest.php", "tests/Cart"), ("totals.blade.php", "resources/views/cart")))
        goto = (f'<div class="ft-pop" style="position: static; width: 520px"><div class="ft-pophead"><b>Go to File</b>'
                f'<span class="ft-scope">⇧⌘O or ⌘P · lumen-shop · Shared folder</span></div>'
                f'<div style="padding: 8px 10px">' + b.xi("Field", search=True, value="tot", focused=True) + f"</div>{rows}"
                '<div class="ft-popfoot">vendor and node_modules skipped</div></div>')
        return card("B · a Search tab in the side panel", panel, 300) + card("Shift+Cmd+O · Go to File", goto, 520)
    return themes(b, cards, 560, 1120)


GROUPS = [
    ("icons", "F36 · Larger agent icons in the tabs — choose a size"),
    ("access", "F31 · Codex — Full Access — choose the tab's mark"),
    ("run", "F26 · Run a suggested ! command — choose the button's place"),
    ("notices", "F28 · The notification history — choose A, B or C"),
    ("groups", "F29 · Tab groups — choose the look"),
    ("markdown", "F32 · Markdown — choose where the switch sits"),
    ("search", "F33 · Search — choose where Find in Files lives"),
]


def main():
    canvas_path = ROOT / "canvas.json"
    canvas = json.loads(canvas_path.read_text(encoding="utf-8"))
    for name in [k for k, v in canvas["boards"].items() if v.get("page") == PAGE]:
        del canvas["boards"][name]
    canvas["order"] = [n for n in canvas["order"] if n in canvas["boards"]]
    canvas["notes"] = {k: v for k, v in canvas["notes"].items() if v.get("page") != PAGE}
    canvas["pages"] = [p for p in canvas["pages"] if p["id"] != PAGE] + [{"id": PAGE, "name": "Features · phase 21"}]
    canvas["launch"] = {"view": "canvas", "page": PAGE}
    y = 0
    for group, label in GROUPS:
        members = [bd for bd in BOARDS if bd["group"] == group]
        canvas["notes"][f"f-group-{group}"] = {"x": 0, "y": y - 260, "text": label, "kind": "title1",
                                               "maxW": sum(m["w"] + 80 for m in members) - 80, "page": PAGE}
        x = 0
        for bd in members:
            b = P.Board()
            markup = bd["fn"](b)
            vals = {k: v for k, v in b.vals.items() if v is not None}
            text = P.page(bd["title"], markup, vals, bd["w"], bd["h"])
            text = text.replace("a:hover{color:var(--text-link)}</style>", "a:hover{color:var(--text-link)}" + (CSS + bd["css"]).replace("\n", "") + "</style>", 1)
            (ROOT / bd["file"]).write_text(text, encoding="utf-8")
            canvas["boards"][bd["file"]] = {"x": x, "y": y, "w": bd["w"], "h": bd["h"], "title": bd["title"], "page": PAGE}
            canvas["order"].append(bd["file"])
            canvas["notes"][f"f-note-{bd['file'][:-8]}"] = {"x": x, "y": y + bd["h"] + 40, "w": 900, "maxH": 640, "text": bd["note"],
                                                            "size": "m", "fill": "gray", "page": PAGE}
            x += bd["w"] + 80
        y += max(m["h"] for m in members) + 40 + 640 + 260 + 120
    canvas_path.write_text(json.dumps(canvas, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"{len(BOARDS)} feature boards written")


if __name__ == "__main__":
    main()
