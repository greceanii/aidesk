#!/usr/bin/env python3
"""Writes the three direction boards of phase 15.3 into design/prototype/.

Each board is the main window of AIDesk in the light and the dark theme, drawn
with one direction's palette, fonts, geometry, tab and row shapes and density.
The markup is the same for every direction (only the CSS variables differ), so
the boards compare the look, not the content. The content is invented fixture
data: no real project, path or session.

Usage: python3 design/scripts/directions.py  (Python 3.9, standard library only)
It also prints the contrast numbers each board's canvas note quotes.
"""

import json
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from contrast import ratio  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[1] / "prototype"

UI_FONT = '-apple-system, BlinkMacSystemFont, "SF Pro Text", "Helvetica Neue", Arial, sans-serif'
SF_MONO = 'ui-monospace, "SF Mono", SFMono-Regular, Menlo, monospace'

# One direction = a name, a line of intent, geometry and fonts, and the two
# themes' colours. Keys of a theme are the CSS variables of the board.
DIRECTIONS = {
    "A": {
        "file": "Direction-A.dc.html",
        "title": "Direction A · Refined Islands",
        "geometry": {
            "radius": "10px", "gap": "6px", "topbar": "40px", "status": "24px", "row": "24px",
            "tab-h": "28px", "tab-radius": "6px", "tab-pad": "0 10px", "tabrow-h": "36px",
            "tab-align": "center", "row-radius": "4px", "row-inset": "4px", "ui-size": "13px",
            "ui-small": "11px", "sidebar-w": "248px", "panel-w": "280px",
        },
        "mono": SF_MONO,
        "font_link": None,
        "themes": {
            "light": {
                "frame": "#E6E8EC", "island": "#FFFFFF", "inset": "#F5F6F8", "line": "#E6E8EC",
                "text-1": "#16181C", "text-2": "#50545C", "text-3": "#62666E", "link": "#2459C7",
                "accent": "#2E6BE6", "on-accent": "#FFFFFF", "sel": "#DCE7FD", "sel-text-3": "#50545C",
                "tab-sel-bg": "#E8EFFD", "tab-sel-border": "#A9C3F7", "tabrow-bg": "#FFFFFF",
                "control": "#FFFFFF", "control-border": "#D3D6DC",
                "working": "#2E6BE6", "waiting": "#C26A06", "finished": "#2F8A55", "failed": "#D23F4A",
                "idle": "#868A92", "ended": "#A9ACB2",
                "warn-bg": "#FFF5E8", "warn-border": "#F2CD98", "warn-text": "#9A5300",
                "ok-bg": "#F2F9F4", "ok-border": "#B7DBC2", "info-bg": "#EEF3FE", "info-border": "#BCD0FA",
                "t-bg": "#FFFFFF", "t-fg": "#000000", "t-dim": "#6C707E", "t-red": "#C93645",
                "t-green": "#357D1F", "t-yellow": "#8F8400", "t-blue": "#225CD6", "t-magenta": "#6E32E5",
                "t-cyan": "#007A80", "t-add": "#E1F3E1", "t-del": "#FBE5E7", "t-cursor": "#000000",
            },
            "dark": {
                "frame": "#27292E", "island": "#18191C", "inset": "#202226", "line": "#27292E",
                "text-1": "#DCDEE3", "text-2": "#A3A7AE", "text-3": "#959AA2", "link": "#7AA6FF",
                "accent": "#4C84F5", "on-accent": "#FFFFFF", "sel": "#253A63", "sel-text-3": "#A3A7AE",
                "tab-sel-bg": "#22355A", "tab-sel-border": "#30508D", "tabrow-bg": "#18191C",
                "control": "#18191C", "control-border": "#3D4047",
                "working": "#4C84F5", "waiting": "#D98E2B", "finished": "#4FAE72", "failed": "#E5656E",
                "idle": "#7D818A", "ended": "#53565C",
                "warn-bg": "#3D2E1B", "warn-border": "#6A4A20", "warn-text": "#E3A350",
                "ok-bg": "#1E3527", "ok-border": "#2C5A3D", "info-bg": "#1F2E4C", "info-border": "#30508D",
                "t-bg": "#18191C", "t-fg": "#BCBEC4", "t-dim": "#7A7E85", "t-red": "#F27481",
                "t-green": "#6BCC62", "t-yellow": "#E0CE70", "t-blue": "#5594FA", "t-magenta": "#C092FA",
                "t-cyan": "#47CCBD", "t-add": "#203A27", "t-del": "#45252A", "t-cursor": "#CED0D6",
            },
        },
        "keeps": "the Islands frame, 10 pt islands, pill tabs with a border, the IDE density (24 pt rows, 28 pt tabs), "
        "the blue accent, SF Pro and SF Mono 13, the IDE terminal palette",
        "changes": "softer black text, every text level ≥ 4.5:1 on islands and the frame (Islands' dark "
        "text-secondary was 3.9:1), a 6 pt gap, one warm-to-cool agent state scale shared by tabs, rows and the "
        "status bar, banners with a darker warning text",
    },
    "B": {
        "file": "Direction-B.dc.html",
        "title": "Direction B · Graphite",
        "geometry": {
            "radius": "8px", "gap": "4px", "topbar": "36px", "status": "22px", "row": "22px",
            "tab-h": "30px", "tab-radius": "6px 6px 0 0", "tab-pad": "0 12px", "tabrow-h": "34px",
            "tab-align": "flex-end", "row-radius": "0px", "row-inset": "0px", "ui-size": "13px",
            "ui-small": "11px", "sidebar-w": "236px", "panel-w": "268px",
        },
        "mono": SF_MONO,
        "font_link": None,
        "themes": {
            "light": {
                "frame": "#E7E8EB", "island": "#FFFFFF", "inset": "#F1F2F4", "line": "#E7E8EB",
                "text-1": "#111214", "text-2": "#4D5056", "text-3": "#64676D", "link": "#2B2D31",
                "accent": "#2B2D31", "on-accent": "#FFFFFF", "sel": "#E6E7EA", "sel-text-3": "#64676D",
                "tab-sel-bg": "#FFFFFF", "tab-sel-border": "transparent", "tabrow-bg": "#F1F2F4",
                "control": "#FFFFFF", "control-border": "#C9CBD0",
                "working": "#1F6FEB", "waiting": "#C45C00", "finished": "#1E8A4C", "failed": "#D1293D",
                "idle": "#80838A", "ended": "#AEB0B5",
                "warn-bg": "#FFF1E3", "warn-border": "#F0C08F", "warn-text": "#9E4A00",
                "ok-bg": "#EDF7F1", "ok-border": "#A9D7B9", "info-bg": "#EDF3FE", "info-border": "#B4CCF8",
                "t-bg": "#FFFFFF", "t-fg": "#111214", "t-dim": "#6B6E74", "t-red": "#C4243A",
                "t-green": "#1D7F45", "t-yellow": "#8A6D00", "t-blue": "#1F5FD1", "t-magenta": "#8A3FC7",
                "t-cyan": "#0B7A86", "t-add": "#E4F4E9", "t-del": "#FCE7E9", "t-cursor": "#111214",
            },
            "dark": {
                "frame": "#222327", "island": "#111214", "inset": "#18191C", "line": "#222327",
                "text-1": "#E6E7EA", "text-2": "#A6A9AF", "text-3": "#8E9198", "link": "#E6E7EA",
                "accent": "#E6E7EA", "on-accent": "#111214", "sel": "#26282C", "sel-text-3": "#8E9198",
                "tab-sel-bg": "#111214", "tab-sel-border": "transparent", "tabrow-bg": "#18191C",
                "control": "#111214", "control-border": "#45474D",
                "working": "#4A8BFF", "waiting": "#F08A24", "finished": "#3FBF6F", "failed": "#F2555F",
                "idle": "#7C7F86", "ended": "#4A4C52",
                "warn-bg": "#3A2410", "warn-border": "#6E4317", "warn-text": "#F5A55A",
                "ok-bg": "#12301E", "ok-border": "#225A38", "info-bg": "#152847", "info-border": "#26467A",
                "t-bg": "#0C0D0F", "t-fg": "#D4D6DA", "t-dim": "#7C7F86", "t-red": "#FF6B73",
                "t-green": "#4FD27E", "t-yellow": "#E9C75A", "t-blue": "#6EA2FF", "t-magenta": "#C98BFF",
                "t-cyan": "#4FD1D9", "t-add": "#163322", "t-del": "#3F1D21", "t-cursor": "#E6E7EA",
            },
        },
        "keeps": "the islands on a frame, the layout, SF Pro and SF Mono 13",
        "changes": "colour only for the agents: a graphite ink accent (native controls take the graphite tint), "
        "neutral selection, tabs joined to the terminal below them like folder tabs on an inset row, full-width "
        "square rows, a compact density (22 pt rows, 36 pt top bar, 4 pt gaps, 8 pt islands), a deeper dark "
        "terminal and its own ANSI palette",
    },
    "C": {
        "file": "Direction-C.dc.html",
        "title": "Direction C · Studio",
        "geometry": {
            "radius": "14px", "gap": "8px", "topbar": "44px", "status": "26px", "row": "28px",
            "tab-h": "30px", "tab-radius": "999px", "tab-pad": "0 14px", "tabrow-h": "42px",
            "tab-align": "center", "row-radius": "8px", "row-inset": "6px", "ui-size": "13px",
            "ui-small": "11px", "sidebar-w": "256px", "panel-w": "288px",
        },
        "mono": '"JetBrains Mono", ' + SF_MONO,
        "font_link": "https://fonts.googleapis.com/css2?family=JetBrains+Mono:wght@400;600&amp;display=swap",
        "themes": {
            "light": {
                "frame": "#E9E6E1", "island": "#FFFEFB", "inset": "#F6F4F0", "line": "#EDEAE5",
                "text-1": "#1D1B18", "text-2": "#55514B", "text-3": "#67625A", "link": "#0B6B64",
                "accent": "#0E7A72", "on-accent": "#FFFFFF", "sel": "#DCEFEC", "sel-text-3": "#55514B",
                "tab-sel-bg": "#DCEFEC", "tab-sel-border": "transparent", "tabrow-bg": "#FFFEFB",
                "control": "#FFFEFB", "control-border": "#D5D1CA",
                "working": "#2D69D6", "waiting": "#B85F00", "finished": "#2E7D4F", "failed": "#C8383F",
                "idle": "#8A857D", "ended": "#B2ADA5",
                "warn-bg": "#FCF0E0", "warn-border": "#EDC58F", "warn-text": "#8F4A00",
                "ok-bg": "#EEF6F0", "ok-border": "#B3D6BF", "info-bg": "#E8F4F2", "info-border": "#A9D6D0",
                "t-bg": "#FFFEFB", "t-fg": "#24211D", "t-dim": "#6C675F", "t-red": "#B8323A",
                "t-green": "#2E7D4F", "t-yellow": "#866000", "t-blue": "#2D69D6", "t-magenta": "#8E44AD",
                "t-cyan": "#0E7A72", "t-add": "#E5F2E7", "t-del": "#F8E4E2", "t-cursor": "#24211D",
            },
            "dark": {
                "frame": "#2A2724", "island": "#181715", "inset": "#211F1C", "line": "#2A2724",
                "text-1": "#E8E4DD", "text-2": "#B0AAA1", "text-3": "#9A948B", "link": "#5CC7BA",
                "accent": "#38B2A4", "on-accent": "#0D1F1D", "sel": "#1D3A37", "sel-text-3": "#B0AAA1",
                "tab-sel-bg": "#1D3A37", "tab-sel-border": "transparent", "tabrow-bg": "#181715",
                "control": "#181715", "control-border": "#46423D",
                "working": "#5B93F2", "waiting": "#E49A3E", "finished": "#5DB57F", "failed": "#E8686E",
                "idle": "#8D877E", "ended": "#4E4A45",
                "warn-bg": "#3B2B17", "warn-border": "#68481F", "warn-text": "#EBA752",
                "ok-bg": "#1C3324", "ok-border": "#2D5A3C", "info-bg": "#163331", "info-border": "#25564F",
                "t-bg": "#181715", "t-fg": "#D9D4CC", "t-dim": "#8D877E", "t-red": "#EE7A72",
                "t-green": "#7CC48F", "t-yellow": "#E8C46A", "t-blue": "#7BA7F5", "t-magenta": "#CF97E8",
                "t-cyan": "#5CC7BA", "t-add": "#1F3526", "t-del": "#41231F", "t-cursor": "#E8E4DD",
            },
        },
        "keeps": "the islands on a frame, the layout, SF Pro for the UI and native controls",
        "changes": "warm neutrals, a teal accent apart from the blue of a working agent, roomy geometry "
        "(14 pt islands, 8 pt gaps, 28 pt rows, 44 pt top bar), capsule tabs without a border, inset rounded rows, "
        "JetBrains Mono 13 in the terminal (SIL OFL 1.1, would be bundled; SF Mono is the fallback), a warm "
        "terminal palette",
    },
}

ICONS = {
    "sidebar": '<rect x="2.5" y="3.5" width="15" height="13" rx="2"/><path d="M7.5 3.5v13"/>',
    "panel": '<rect x="2.5" y="3.5" width="15" height="13" rx="2"/><path d="M12.5 3.5v13"/>',
    "split": '<rect x="2.5" y="3.5" width="15" height="13" rx="2"/><path d="M10 3.5v13"/>',
    "search": '<circle cx="8.5" cy="8.5" r="5"/><path d="M12.5 12.5l4 4"/>',
    "plus": '<path d="M10 4v12M4 10h12"/>',
    "chevron-down": '<path d="M6 8l4 4 4-4"/>',
    "chevron-right": '<path d="M8 6l4 4-4 4"/>',
    "chevron-left": '<path d="M12 6l-4 4 4 4"/>',
    "list": '<path d="M7 6h10M7 10h10M7 14h10"/><path d="M3.5 6h.01M3.5 10h.01M3.5 14h.01"/>',
    "folder": '<path d="M2.5 6a1.5 1.5 0 0 1 1.5-1.5h3.5l1.5 2h7a1.5 1.5 0 0 1 1.5 1.5v6.5a1.5 1.5 0 0 1-1.5 1.5H4a1.5 1.5 0 0 1-1.5-1.5z"/>',
    "file": '<path d="M5.5 2.5h6l3.5 3.5v11.5h-9.5z"/><path d="M11.5 2.5v3.5H15"/>',
    "branch": '<circle cx="6" cy="5" r="1.8"/><circle cx="6" cy="15" r="1.8"/><circle cx="14" cy="7" r="1.8"/><path d="M6 6.8v6.4M14 8.8c0 3-8 2-8 4.4"/>',
    "bell": '<path d="M5.5 13.5V9a4.5 4.5 0 0 1 9 0v4.5l1.5 1.5H4z"/><path d="M8.5 17h3"/>',
    "more": '<path d="M5 10h.01M10 10h.01M15 10h.01"/>',
    "pin": '<path d="M8 3h4l-.5 5 2.5 2.5H6L8.5 8z"/><path d="M10 10.5V17"/>',
}


def icon(name, size=16, color="var(--text-2)", label=None):
    hidden = 'aria-hidden="true"' if label is None else f'role="img" aria-label="{label}"'
    return (
        f'<svg {hidden} width="{size}" height="{size}" viewBox="0 0 20 20" fill="none" stroke="{color}" '
        f'stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" style="flex: none">{ICONS[name]}</svg>'
    )


def dot(state, unread=False, filled=True):
    color = f"var(--{state})"
    inner = (
        f'<span style="width: 7px; height: 7px; border-radius: 50%; box-sizing: border-box; '
        f'background: {color if filled else "transparent"}; border: 1.2px solid {color}"></span>'
    )
    ring = f"border: 1.5px solid {color};" if unread else ""
    return (
        f'<span aria-hidden="true" style="width: 13px; height: 13px; flex: none; box-sizing: border-box; '
        f'border-radius: 50%; display: flex; align-items: center; justify-content: center; {ring}">{inner}</span>'
    )


SMALL = "font-size: var(--ui-small); line-height: 14px"


def sidebar():
    def row(name, detail, selected=False, badge=None, icon_name="folder"):
        bg = "var(--sel)" if selected else "transparent"
        detail_color = "var(--sel-text-3)" if selected else "var(--text-3)"
        badge_html = ""
        if badge:
            kind, count = badge
            badge_html = (
                f'<span style="margin-left: auto; min-width: 18px; height: 16px; padding: 0 5px; box-sizing: border-box; '
                f'border-radius: 4px; background: var(--{kind}-bg); border: 1px solid var(--{kind}-border); '
                f'{SMALL}; font-weight: 600; display: flex; align-items: center; justify-content: center">{count}</span>'
            )
        return (
            f'<a href="#" style="margin: 0 var(--row-inset); padding: 4px 8px; border-radius: var(--row-radius); '
            f'background: {bg}; display: flex; gap: 8px; align-items: flex-start; color: var(--text-1); '
            f'text-decoration: none; min-height: var(--row)">'
            f'<span style="padding-top: 2px">{icon(icon_name, 15)}</span>'
            f'<span style="display: flex; flex-direction: column; min-width: 0">'
            f'<span style="line-height: 18px">{name}</span>'
            f'<span style="{SMALL}; color: {detail_color}">{detail}</span></span>{badge_html}</a>'
        )

    def attention(state, title, detail, time):
        return (
            f'<a href="#" style="margin: 0 var(--row-inset); padding: 4px 8px; border-radius: var(--row-radius); '
            f'display: flex; gap: 8px; align-items: flex-start; color: var(--text-1); text-decoration: none">'
            f'<span style="padding-top: 3px">{dot(state, unread=True)}</span>'
            f'<span style="display: flex; flex-direction: column; flex: 1; min-width: 0">'
            f'<span style="display: flex; justify-content: space-between; gap: 8px; line-height: 18px">'
            f'<span>{title}</span><span style="{SMALL}; line-height: 18px; color: var(--text-3); '
            f'font-variant-numeric: tabular-nums">{time}</span></span>'
            f'<span style="{SMALL}; color: var(--text-3)">{detail}</span></span></a>'
        )

    def header(text, chevron=False):
        chev = icon("chevron-down", 12, "var(--text-3)") if chevron else ""
        return (
            f'<div style="padding: 12px 14px 4px; display: flex; gap: 4px; align-items: center; {SMALL}; '
            f'font-weight: 600; color: var(--text-2)">{chev}{text}</div>'
        )

    return (
        '<nav aria-label="Projects" style="width: var(--sidebar-w); flex: none; background: var(--island); '
        'border-radius: var(--radius); display: flex; flex-direction: column; overflow: hidden">'
        '<div style="padding: 10px var(--row-inset) 2px">'
        '<button type="button" style="all: unset; box-sizing: border-box; width: 100%; height: 28px; padding: 0 8px; '
        'border-radius: 6px; background: var(--inset); display: flex; align-items: center; gap: 6px; '
        'color: var(--text-2); font: inherit">' + icon("search", 14) + '<span>Search</span>'
        '<span style="margin-left: auto; color: var(--text-3)">⌘K</span></button></div>'
        + header("Attention")
        + attention("waiting", "Fix flaky invoice test", "lumen-shop · needs permission", "14:21")
        + attention("finished", "Docs search", "orbit-docs · finished", "14:02")
        + header("Pinned")
        + row("lumen-shop", "6 sessions · 3 running", selected=True, badge=("warn", 1), icon_name="pin")
        + row("harbor-api", "4 sessions · 1 running", icon_name="pin")
        + header("Clients", chevron=True)
        + row("quill-cms", "3 sessions · 1 running")
        + row("atlas-billing", "no sessions")
        + header("Projects")
        + row("orbit-docs", "2 sessions · 1 finished", badge=("ok", 1))
        + row("sandbox", "1 session")
        + '<div style="margin-top: auto; padding: 8px 14px 10px; display: flex; gap: 6px; align-items: center; '
        'color: var(--text-1)">' + icon("plus", 14, "var(--text-1)") + '<span>Add Project</span></div></nav>'
    )


def tab(mark, title, state, selected=False, unread=False, filled=True):
    if selected:
        style = "background: var(--tab-sel-bg); border: 1px solid var(--tab-sel-border); color: var(--text-1)"
    else:
        style = "background: transparent; border: 1px solid transparent; color: var(--text-1); opacity: 0.78"
    return (
        f'<button type="button" style="all: unset; box-sizing: border-box; height: var(--tab-h); '
        f'padding: var(--tab-pad); border-radius: var(--tab-radius); {style}; display: flex; gap: 6px; '
        f'align-items: center; white-space: nowrap; font: inherit">{dot(state, unread, filled)}'
        f'<span style="font-family: var(--mono); {SMALL}; color: var(--text-3)">{mark}</span>'
        f"<span>{title}</span></button>"
    )


def workspace():
    tabs = (
        tab("C", "Checkout totals", "working", selected=True)
        + tab("X", "Fix flaky invoice test", "waiting", unread=True)
        + tab("$", "Dev server", "idle", filled=False)
        + tab("C", "Price rounding", "finished")
        + tab("X", "Refund webhook", "idle")
        + tab("C", "Migrate coupons", "failed")
    )
    tab_row = (
        '<div style="height: var(--tabrow-h); flex: none; display: flex; align-items: var(--tab-align); gap: 4px; '
        'padding: 0 8px; background: var(--tabrow-bg); border-bottom: 1px solid var(--line)">'
        + icon("chevron-left", 14, "var(--text-3)")
        + '<div style="display: flex; gap: 4px; align-items: var(--tab-align); flex: 1; min-width: 0; overflow: hidden">'
        + tabs
        + "</div>"
        + '<div style="display: flex; gap: 10px; align-items: center; align-self: center; padding-left: 4px">'
        + icon("chevron-right", 14)
        + '<span style="display: flex; gap: 5px; align-items: center">'
        + icon("list", 15, "var(--text-1)")
        + "<span>All 24</span></span>"
        + icon("plus", 15, "var(--text-1)")
        + "</div></div>"
    )
    header = (
        '<div style="height: 30px; flex: none; display: flex; align-items: center; gap: 8px; padding: 0 12px; '
        'border-bottom: 1px solid var(--line)">'
        '<span style="font-weight: 600">Claude Code · Checkout totals</span>'
        f'<span style="{SMALL}; color: var(--text-3)">~/work/lumen-shop</span>'
        '<span style="margin-left: auto; display: flex; gap: 6px; align-items: center">'
        + dot("working")
        + '<span style="font-variant-numeric: tabular-nums">working · 3m 12s</span></span>'
        + icon("more", 16)
        + "</div>"
    )
    T = "color: var(--t-dim)"
    lines = [
        ("", '<span style="color: var(--t-dim)">&gt;</span> Make the cart total use the new rounding rules and update the tests.'),
        ("", " "),
        ("", '<span style="color: var(--t-green)">●</span> I&#39;ll check how the totals are computed first.'),
        ("", " "),
        ("", '<span style="color: var(--t-green)">●</span> <b>Read</b>(src/Cart/Totals.php)'),
        ("", f'<span style="{T}">  ⎿  Read 142 lines</span>'),
        ("", " "),
        ("", '<span style="color: var(--t-green)">●</span> <b>Update</b>(src/Cart/Totals.php)'),
        ("", f'<span style="{T}">  ⎿  Updated src/Cart/Totals.php with 1 addition and 1 removal</span>'),
        ("", f'<span style="{T}">       56</span>        $sum = $this-&gt;subtotal() - $this-&gt;discount();'),
        ("del", '<span style="color: var(--t-red)">       57 -</span>      return round($sum, 2);'),
        ("add", '<span style="color: var(--t-green)">       57 +</span>      return Money::round($sum, $this-&gt;currency);'),
        ("", f'<span style="{T}">       58</span>    }}'),
        ("", " "),
        ("", '<span style="color: var(--t-green)">●</span> <b>Bash</b>(vendor/bin/phpunit tests/Cart)'),
        ("", f'<span style="{T}">  ⎿  </span><span style="color: var(--t-green)">OK (48 tests, 131 assertions)</span>'),
        ("", " "),
        ("", '<span style="color: var(--t-magenta)">✻ Checking the coupon path…</span> '
             f'<span style="{T}">(3m 12s · esc to interrupt)</span>'),
        ("", " "),
        ("", f'<span style="{T}">────────────────────────────────────────────────────────────────────────────</span>'),
        ("", '<span style="color: var(--t-dim)">&gt;</span> <span style="background: var(--t-cursor)"> </span>'),
        ("", f'<span style="{T}">────────────────────────────────────────────────────────────────────────────</span>'),
        ("", f'<span style="{T}">  ⏵⏵ accept edits on (shift+tab to cycle)</span>'),
    ]
    body = "".join(
        f'<div style="white-space: pre; padding: 0 12px; '
        f'background: {"var(--t-" + kind + ")" if kind else "transparent"}">{text}</div>'
        for kind, text in lines
    )
    terminal = (
        '<div role="img" aria-label="Claude Code terminal output" style="flex: 1; min-height: 0; background: var(--t-bg); '
        'color: var(--t-fg); font-family: var(--mono); font-size: 13px; line-height: 17px; padding-top: 6px; '
        'font-variant-ligatures: none; '
        'overflow: hidden">' + body + "</div>"
    )
    return (
        '<section aria-label="Workspace" style="flex: 1; min-width: 0; background: var(--island); '
        'border-radius: var(--radius); display: flex; flex-direction: column; overflow: hidden">'
        + tab_row + header + terminal + "</section>"
    )


def side_panel():
    def segment(text, on=False):
        bg = "background: var(--control); box-shadow: 0 0 0 0.5px var(--control-border), 0 1px 1px rgba(0,0,0,0.12);" if on else ""
        return (
            f'<span style="flex: 1; text-align: center; padding: 2px 0; border-radius: 5px; {bg} '
            f'color: var(--text-1)">{text}</span>'
        )

    def node(depth, name, kind, open_=False, selected=False, dim=False):
        chevron = ""
        if kind == "folder":
            chevron = icon("chevron-down" if open_ else "chevron-right", 11, "var(--text-3)")
        else:
            chevron = '<span style="width: 11px; flex: none"></span>'
        sym = icon("folder", 14, "var(--text-3)" if dim else "var(--link)") if kind == "folder" else icon("file", 14, "var(--text-3)")
        color = "var(--text-3)" if dim else "var(--text-1)"
        bg = "var(--sel)" if selected else "transparent"
        return (
            f'<div style="margin: 0 var(--row-inset); height: var(--row); border-radius: var(--row-radius); '
            f'background: {bg}; display: flex; align-items: center; gap: 4px; padding-left: {8 + depth * 14}px; '
            f'color: {color}">{chevron}{sym}<span style="margin-left: 2px">{name}</span></div>'
        )

    tree = (
        node(0, "src", "folder", open_=True)
        + node(1, "Cart", "folder", open_=True)
        + node(2, "Coupon.php", "file")
        + node(2, "Totals.php", "file", selected=True)
        + node(1, "Money", "folder")
        + node(1, "Orders", "folder")
        + node(0, "tests", "folder")
        + node(0, "vendor", "folder", dim=True)
        + node(0, "composer.json", "file")
        + node(0, "phpunit.xml", "file")
        + node(0, "README.md", "file")
    )
    return (
        '<aside aria-label="Side panel" style="width: var(--panel-w); flex: none; background: var(--island); '
        'border-radius: var(--radius); display: flex; flex-direction: column; overflow: hidden">'
        '<div style="padding: 10px 10px 6px"><div role="tablist" style="display: flex; padding: 2px; border-radius: 7px; '
        f'background: var(--inset); box-shadow: inset 0 0 0 0.5px var(--control-border); {SMALL}; line-height: 16px">'
        + segment("Files", True)
        + segment("Changes")
        + segment("Session")
        + segment("Timeline")
        + "</div></div>"
        '<div style="padding: 4px 14px 8px; display: flex; flex-direction: column; gap: 2px">'
        '<span style="font-weight: 600">lumen-shop <span style="font-weight: 400; color: var(--text-3)">· Shared folder</span></span>'
        f'<span style="{SMALL}; color: var(--text-3)">~/work/lumen-shop</span></div>'
        '<div style="margin: 0 10px 6px; height: 26px; padding: 0 8px; border-radius: 6px; background: var(--control); '
        'box-shadow: inset 0 0 0 1px var(--control-border); display: flex; align-items: center; gap: 6px; color: var(--text-3)">'
        + icon("search", 13, "var(--text-3)")
        + "<span>Find File</span><span style=\"margin-left: auto\">⌘P</span></div>"
        + tree
        + "</aside>"
    )


def top_bar():
    lights = "".join(
        f'<span style="width: 12px; height: 12px; border-radius: 50%; background: {c}; '
        f'box-shadow: inset 0 0 0 0.5px rgba(0,0,0,0.18)"></span>'
        for c in ("#FF5F57", "#FEBC2E", "#28C840")
    )
    banner = (
        '<span style="margin: 0 auto; display: flex; align-items: center; gap: 8px; height: 26px; padding: 0 10px; '
        'border-radius: 6px; background: var(--warn-bg); border: 1px solid var(--warn-border)">'
        + icon("bell", 14, "var(--warn-text)")
        + "<span>Codex in lumen-shop is waiting for permission</span>"
        '<a href="#" style="font-weight: 600; color: var(--text-1); text-decoration: none">Open</a></span>'
    )
    return (
        '<header style="height: var(--topbar); flex: none; display: flex; align-items: center; gap: 12px; padding: 0 14px">'
        f'<span style="display: flex; gap: 8px; padding-right: 8px">{lights}</span>'
        + icon("sidebar", 18, "var(--accent)", "Projects")
        + '<span style="font-weight: 600">lumen-shop</span>'
        '<span style="color: var(--text-3)">~/work/lumen-shop</span>'
        '<span style="display: flex; gap: 4px; align-items: center; color: var(--text-3)">'
        + icon("branch", 14, "var(--text-3)")
        + "main</span>"
        + banner
        + '<span style="display: flex; gap: 4px; align-items: center">'
        + icon("plus", 15, "var(--text-1)")
        + "Session"
        + icon("chevron-down", 12, "var(--text-1)")
        + "</span>"
        + icon("split", 18, "var(--text-1)", "Split")
        + icon("panel", 18, "var(--accent)", "Side panel")
        + "</header>"
    )


def status_bar():
    return (
        f'<footer style="height: var(--status); flex: none; display: flex; align-items: center; gap: 10px; '
        f'padding: 0 14px; {SMALL}; color: var(--text-2)">'
        "<span>Claude Code · ~/work/lumen-shop</span>"
        '<span style="display: flex; gap: 5px; align-items: center">'
        + dot("working")
        + '<span style="font-variant-numeric: tabular-nums">working · 3m 12s</span></span>'
        '<span style="margin-left: auto">5 sessions running</span></footer>'
    )


def window(theme):
    return (
        f'<div data-theme="{theme}" style="width: 1440px; height: 900px; box-sizing: border-box; border-radius: 10px; '
        "overflow: hidden; background: var(--frame); color: var(--text-1); font-family: var(--ui-font); "
        "font-size: var(--ui-size); line-height: 18px; display: flex; flex-direction: column; "
        'box-shadow: 0 0 0 0.5px rgba(0,0,0,0.25)">'
        + top_bar()
        + '<div style="flex: 1; min-height: 0; display: flex; gap: var(--gap); padding: 0 var(--gap)">'
        + sidebar()
        + workspace()
        + side_panel()
        + "</div>"
        + status_bar()
        + "</div>"
    )


def css(direction):
    root = {"ui-font": UI_FONT, "mono": direction["mono"], **direction["geometry"]}
    out = ["body{margin:0}", "a{color:inherit}a:hover{color:inherit}"]
    out.append(".board{" + ";".join(f"--{k}:{v}" for k, v in root.items()) + "}")
    for theme, values in direction["themes"].items():
        out.append(f'[data-theme="{theme}"]{{' + ";".join(f"--{k}:{v}" for k, v in values.items()) + "}")
    return "\n".join(out)


def board(direction):
    link = (
        f'<link rel="stylesheet" href="{direction["font_link"]}">\n' if direction["font_link"] else ""
    )
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{direction["title"]}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
{link}<style>
{css(direction)}
</style>
</helmet>
<div class="board" style="width: 1440px; height: 1840px; display: flex; flex-direction: column; gap: 40px">
{window("light")}
{window("dark")}
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":1440,"height":1840}}}}'>
class Component extends DCLogic {{
renderVals() {{
return {{}};
}}
}}
</script>
</body>
</html>
"""


def contrast_line(direction):
    parts = []
    for theme in ("light", "dark"):
        c = direction["themes"][theme]
        island, frame = c["island"], c["frame"]
        text = [ratio(c[k], island) for k in ("text-1", "text-2", "text-3")]
        on_frame = min(ratio(c[k], frame) for k in ("text-1", "text-2", "text-3"))
        states = min(ratio(c[k], island) for k in ("working", "waiting", "finished", "failed", "idle"))
        parts.append(
            f"{theme}: island/frame {ratio(island, frame):.2f}:1, text {text[0]:.1f} / {text[1]:.1f} / "
            f"{text[2]:.1f}:1 on islands (≥ {on_frame:.1f} on the frame), agent dots ≥ {states:.1f}:1, "
            f"terminal {ratio(c['t-fg'], c['t-bg']):.1f}:1"
        )
    return "; ".join(parts)


def main():
    ROOT.mkdir(parents=True, exist_ok=True)
    notes = {}
    for key, direction in DIRECTIONS.items():
        (ROOT / direction["file"]).write_text(board(direction), encoding="utf-8")
        line = contrast_line(direction)
        notes[key] = line
        print(f"{direction['title']}: {line}")
    if "--json" in sys.argv:
        json.dump(notes, sys.stdout, indent=1)


if __name__ == "__main__":
    main()
