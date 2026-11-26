#!/usr/bin/env python3
"""Writes the boards of phase 22 (the third batch, version 1.1.1) into
design/prototype/ and their entries into design/prototype/canvas.json, on the
page "Batch 3 · phase 22". The other pages are kept.

Groups (the user's list of 2026-11-26):
  F38  Images in the editor: a picture with Fit / 100 % and zoom; SVG with Code / Split / Preview.
  F40  Groups of projects made and changed in the app; groups in any order by dragging.
  F43  "Projects / In Work" tabs in the projects island: three ways to add and remove a project.
  F44  Many groups and many tabs in one project: five variants.

Every board shows its parts in the light theme above and the dark theme below,
with the system's components (`x-import`) and its tokens, and the helmet styles
of phase 21's boards (`features.py`, `ft-`) plus this file's own (`b3-`).
Variants are lettered; the user chooses. The data are invented fixtures.
Fixture "now": Thursday 26 November 2026, 10:40.

Usage: python3 design/scripts/batch3.py   (Python 3.9, standard library only)
"""

import importlib.util
import json
import pathlib

HERE = pathlib.Path(__file__).resolve().parent


def load(name):
    spec = importlib.util.spec_from_file_location(name, HERE / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


F = load("features")
R = load("requests")
X = F.X
P = F.P
ROOT = P.ROOT
esc = P.esc
ico = F.ico
PAGE = "batch3"

CSS = F.CSS + R.CSS[len(X.CSS):] + """
.b3-gpill .ft-gdot,.b3-switch .ft-gdot,.b3-vhead .ft-gdot,.b3-gtitle .ft-gdot{width:9px;height:9px;border-radius:3px;flex:none}
.b3-col{display:flex;flex-direction:column;gap:8px;flex:none}
.b3-proj{background:var(--island-background);border-radius:var(--island-radius);display:flex;flex-direction:column;overflow:hidden;position:relative}
.b3-proj .ad-island-scroll{flex:1;min-height:0;overflow:hidden}
.b3-sect{display:flex;align-items:center;gap:4px;height:26px;padding:0 8px 0 10px;font-size:11px;line-height:14px;font-weight:600;color:var(--text-muted);position:relative}
.b3-sect .b3-n{font-weight:400;color:var(--text-secondary)}
.b3-sect.is-hover{background:var(--row-hover);border-radius:var(--row-selection-radius);margin:0 4px;padding-left:6px}
.b3-sect.is-drop{box-shadow:inset 0 0 0 1.5px var(--accent);border-radius:var(--row-selection-radius);margin:0 4px;padding-left:6px;background:var(--selection-active)}
.b3-ghost{opacity:.35}
.b3-drop{position:relative;height:2px;margin:-1px 8px;background:var(--accent);border-radius:1px;z-index:1}
.b3-drop::before{content:"";position:absolute;left:-3px;top:-2px;width:6px;height:6px;border-radius:50%;background:var(--accent)}
.b3-lift{position:absolute;background:var(--popup-background);border:1px solid var(--popup-border);border-radius:var(--row-selection-radius);box-shadow:var(--shadow-popup);z-index:5;overflow:hidden}
.b3-lift .ad-row{margin:0}
.b3-head{display:flex;align-items:center;gap:6px;padding:8px 8px 6px;flex:none}
.b3-seg{display:flex;flex:1;height:24px;border-radius:var(--control-radius);background:var(--inset-background);padding:2px;box-sizing:border-box;gap:2px}
.b3-seg span{flex:1;display:flex;align-items:center;justify-content:center;gap:4px;border-radius:5px;font-size:12px;color:var(--text-secondary);white-space:nowrap}
.b3-seg span.is-on{background:var(--island-background);color:var(--text-primary);font-weight:600;box-shadow:0 0 0 .5px var(--separator),0 1px 1px rgba(0,0,0,.06)}
.b3-seg span.is-target{box-shadow:inset 0 0 0 1.5px var(--accent);background:var(--selection-active);color:var(--accent)}
.b3-seg .b3-n{font-weight:400;color:var(--text-secondary);font-variant-numeric:tabular-nums}
.b3-star{margin-left:auto;display:flex;align-items:center;color:var(--text-muted);flex:none}
.b3-star.is-on{color:var(--status-warning)}
.b3-x{margin-left:auto;width:16px;height:16px;border-radius:4px;display:flex;align-items:center;justify-content:center;color:var(--text-muted);flex:none}
.b3-plus{margin-left:auto;width:18px;height:18px;border-radius:9px;display:flex;align-items:center;justify-content:center;color:var(--accent);box-shadow:inset 0 0 0 1px var(--accent);flex:none}
.b3-empty{padding:18px 16px;font-size:12px;line-height:16px;color:var(--text-secondary);text-align:center;display:flex;flex-direction:column;gap:8px;align-items:center}
.b3-hint{font-size:11px;line-height:14px;color:var(--text-secondary);padding:6px 12px 8px;border-top:1px solid var(--separator)}
.b3-check{width:14px;height:14px;border-radius:4px;box-sizing:border-box;box-shadow:inset 0 0 0 1px var(--control-border);display:inline-flex;align-items:center;justify-content:center;flex:none;background:var(--control-background)}
.b3-check.is-on{background:var(--accent);box-shadow:none;color:var(--text-on-accent)}
.b3-viewer{flex:1;display:flex;align-items:center;justify-content:center;min-height:0;position:relative;overflow:hidden;background:var(--editor-background)}
.b3-checker{background-color:var(--editor-background);background-image:linear-gradient(45deg,var(--inset-background) 25%,transparent 25%,transparent 75%,var(--inset-background) 75%),linear-gradient(45deg,var(--inset-background) 25%,transparent 25%,transparent 75%,var(--inset-background) 75%);background-size:16px 16px;background-position:0 0,8px 8px}
.b3-imgbar{display:flex;align-items:center;gap:8px;height:var(--bar-height);padding:0 8px 0 12px;border-bottom:1px solid var(--separator);flex:none;white-space:nowrap}
.b3-imgbar .b3-info{font-size:11px;color:var(--text-secondary);font-variant-numeric:tabular-nums}
.b3-zoom{display:flex;align-items:center;gap:2px;font-size:11px;color:var(--text-primary);font-variant-numeric:tabular-nums}
.b3-zoom b{font-weight:400;min-width:38px;text-align:center}
.b3-mini{display:flex;height:22px;border-radius:var(--control-radius);background:var(--inset-background);padding:2px;box-sizing:border-box;gap:2px}
.b3-mini span{display:flex;align-items:center;padding:0 8px;border-radius:4px;font-size:11px;color:var(--text-secondary)}
.b3-mini span.is-on{background:var(--island-background);color:var(--text-primary);font-weight:600;box-shadow:0 0 0 .5px var(--separator)}
.b3-problem{display:flex;flex-direction:column;align-items:center;gap:8px;text-align:center;max-width:300px;font-size:12px;line-height:16px;color:var(--text-secondary)}
.b3-problem b{color:var(--text-primary);font-size:13px}
.b3-banner{display:flex;align-items:center;gap:8px;padding:6px 12px;font-size:11px;line-height:14px;border-bottom:1px solid var(--info-border);background:var(--info-background);color:var(--text-primary);flex:none}
.b3-ws{background:var(--island-background);border-radius:var(--island-radius);display:flex;flex-direction:column;overflow:hidden;position:relative}
.b3-grow{display:flex;align-items:center;gap:2px;height:30px;padding:0 6px;border-bottom:1px solid var(--separator);flex:none;overflow:hidden;white-space:nowrap}
.b3-gpill{display:inline-flex;align-items:center;gap:5px;height:22px;padding:0 8px;border-radius:var(--tab-radius);font-size:12px;white-space:nowrap;flex:none;color:var(--text-primary)}
.b3-gpill .b3-n{color:var(--text-secondary);font-variant-numeric:tabular-nums;font-size:11px}
.b3-gpill.is-on{background:var(--tab-selected-background);font-weight:600;box-shadow:0 0 0 .5px var(--separator)}
.b3-switch{display:inline-flex;align-items:center;gap:6px;height:24px;padding:0 8px;margin-right:4px;border-radius:var(--control-radius);background:var(--inset-background);font-size:12px;font-weight:600;white-space:nowrap;flex:none}
.b3-switch .b3-n{font-weight:400;color:var(--text-secondary)}
.b3-vt{width:230px;flex:none;border-right:1px solid var(--separator);display:flex;flex-direction:column;overflow:hidden}
.b3-vrow{display:flex;align-items:center;gap:6px;height:24px;padding:0 8px 0 22px;margin:0 4px;border-radius:var(--row-selection-radius);font-size:12px;white-space:nowrap;overflow:hidden}
.b3-vrow.is-on{background:var(--selection-active)}
.b3-vrow .ad-trunc{flex:1;min-width:0}
.b3-vhead{display:flex;align-items:center;gap:6px;height:24px;padding:0 8px;font-size:12px;font-weight:600;white-space:nowrap}
.b3-vhead .b3-n{font-weight:400;color:var(--text-secondary);font-size:11px;margin-left:auto}
.b3-body{flex:1;display:flex;min-height:0}
.b3-term{flex:1;background:var(--terminal-background);min-width:0}
.b3-ov{position:absolute;inset:0;background:var(--window-background);display:flex;flex-direction:column;gap:10px;padding:12px;z-index:4;box-sizing:border-box}
.b3-ovcols{display:flex;gap:10px;flex:1;min-height:0;overflow:hidden}
.b3-ovcol{flex:none;width:168px;display:flex;flex-direction:column;gap:6px}
.b3-ovcard{background:var(--island-background);border-radius:8px;padding:7px 8px;display:flex;flex-direction:column;gap:3px;font-size:12px;box-shadow:0 0 0 .5px var(--separator)}
.b3-ovcard .ft-sub{font-size:11px;color:var(--text-secondary)}
.b3-ovcard.is-on{box-shadow:0 0 0 2px var(--accent)}
.b3-gtitle{display:flex;align-items:center;gap:6px;font-size:12px;font-weight:600;height:20px}
.b3-gtitle .b3-n{font-weight:400;color:var(--text-secondary);font-size:11px}
.b3-allpop{width:300px}
.b3-allpop .ft-pophead{gap:6px}
"""

STAR = ["M8 1.8l1.85 3.85 4.2.55-3.1 2.9.8 4.15L8 11.2l-3.75 2.05.8-4.15-3.1-2.9 4.2-.55z"]
F.ICONS.update({
    "star": STAR, "star.fill": STAR,
    "minus": ["M3.5 8h9"], "plus": ["M8 3.5v9M3.5 8h9"],
    "checkmark": ["M3.5 8.5l3 3 6-7"],
    "rectangle.stack": ["M3 5.5h10v7.5H3z", "M4.5 3.5h7"],
    "sidebar.left": ["M2 3h12v10H2z", "M6 3v10"],
    "square.grid.2x2": ["M2.5 2.5h4.5v4.5H2.5z", "M9 2.5h4.5v4.5H9z", "M2.5 9h4.5v4.5H2.5z", "M9 9h4.5v4.5H9z"],
    "chevron.up.chevron.down": ["M5 6l3-3 3 3", "M5 10l3 3 3-3"],
    "exclamationmark.triangle": ["M8 2.2l6 10.6H2z", "M8 6.3v3", "M8 11v.1"],
})

BOARDS = []


def board(file, title, group, note, w, h):
    def wrap(fn):
        BOARDS.append(dict(file=file, title=title, group=group, note=note, w=w, h=h, fn=fn))
        return fn
    return wrap


themes, card, island = F.themes, F.card, F.island


def row(b, name, detail, color="c6", **kw):
    return R.row(b, esc(name), esc(detail) if detail else None, color, **kw)


def sect(name, count=None, cls=""):
    n = f'<span class="b3-n">{count}</span>' if count is not None else ""
    return f'<div class="b3-sect {cls}">{esc(name)}{n}</div>'


def projects(b, inner, width=250, height=420, head="", foot=""):
    return (f'<div class="b3-proj" style="width: {width}px; height: {height}px">{head}'
            f'<div class="ad-island-scroll">{inner}</div>{foot}</div>')


def seg(items, on=0, target=None):
    spans = ""
    for i, (label, count) in enumerate(items):
        cls = "is-on" if i == on else ("is-target" if i == target else "")
        n = f'<span class="b3-n">{count}</span>' if count is not None else ""
        spans += f'<span class="{cls}">{esc(label)}{n}</span>'
    return f'<div class="b3-seg">{spans}</div>'


def menu(b, items, left, top, width):
    """items: (label, kwargs) or '-'."""
    inner = ""
    for item in items:
        if item == "-":
            inner += '<div class="px-sep"></div>'
        elif isinstance(item, str):
            inner += X.pop_title(b, item)
        else:
            label, kw = item
            inner += X.pop_item(b, label, **kw)
    return X.popup(inner, left, top, width)


def frame(inner, width, height):
    return f'<div style="position: relative; width: {width}px; height: {height}px; flex: none">{inner}</div>'


# ---------- F38 images ----------

PICTURE = """<svg width="{w}" height="{h}" viewBox="0 0 320 180" aria-hidden="true" style="display:block;border-radius:2px">
<defs><linearGradient id="sky{k}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#7DB7F2"/><stop offset="1" stop-color="#F7D9B0"/></linearGradient></defs>
<rect width="320" height="180" fill="url(#sky{k})"/><circle cx="246" cy="52" r="20" fill="#FFF3C4"/>
<path d="M0 132 70 78l46 36 54-50 66 58 84-40v98H0z" fill="#3E7A63"/><path d="M0 150 90 112l70 30 70-24 90 30v32H0z" fill="#2C5A49"/>
<rect x="18" y="16" width="118" height="24" rx="5" fill="#FFFFFF" fill-opacity=".85"/><text x="28" y="33" font-family="-apple-system,Helvetica" font-size="13" font-weight="700" fill="#1F2A37">Lumen · Spring</text></svg>"""

BAG = """<svg width="{s}" height="{s}" viewBox="0 0 48 48" aria-hidden="true" style="display:block">
<rect x="7" y="14" width="34" height="28" rx="6" fill="#3369DB"/><path d="M16 18v-4a8 8 0 0 1 16 0v4" fill="none" stroke="#3369DB" stroke-width="3.4" stroke-linecap="round"/>
<circle cx="18" cy="24" r="2.4" fill="#FFFFFF"/><circle cx="30" cy="24" r="2.4" fill="#FFFFFF"/><path d="M17 31c2 3 12 3 14 0" fill="none" stroke="#FFFFFF" stroke-width="2.4" stroke-linecap="round"/></svg>"""

SVG_SOURCE = [
    ['<span class="sx-tag">&lt;svg</span> <span class="sx-attribute">xmlns</span>=<span class="sx-string">"http://www.w3.org/2000/svg"</span>'],
    ['     <span class="sx-attribute">viewBox</span>=<span class="sx-string">"0 0 48 48"</span><span class="sx-tag">&gt;</span>'],
    ['  <span class="sx-tag">&lt;rect</span> <span class="sx-attribute">x</span>=<span class="sx-string">"7"</span> <span class="sx-attribute">y</span>=<span class="sx-string">"14"</span> <span class="sx-attribute">width</span>=<span class="sx-string">"34"</span> <span class="sx-attribute">height</span>=<span class="sx-string">"28"</span>'],
    ['        <span class="sx-attribute">rx</span>=<span class="sx-string">"6"</span> <span class="sx-attribute">fill</span>=<span class="sx-string">"#3369DB"</span><span class="sx-tag">/&gt;</span>'],
    ['  <span class="sx-tag">&lt;path</span> <span class="sx-attribute">d</span>=<span class="sx-string">"M16 18v-4a8 8 0 0 1 16 0v4"</span>'],
    ['        <span class="sx-attribute">stroke</span>=<span class="sx-string">"#3369DB"</span> <span class="sx-attribute">stroke-width</span>=<span class="sx-string">"3.4"</span><span class="sx-tag">/&gt;</span>'],
    ['  <span class="sx-tag">&lt;circle</span> <span class="sx-attribute">cx</span>=<span class="sx-string">"18"</span> <span class="sx-attribute">cy</span>=<span class="sx-string">"24"</span> <span class="sx-attribute">r</span>=<span class="sx-string">"2.4"</span><span class="sx-tag">/&gt;</span>'],
    ['  <span class="sx-tag">&lt;circle</span> <span class="sx-attribute">cx</span>=<span class="sx-string">"30"</span> <span class="sx-attribute">cy</span>=<span class="sx-string">"24"</span> <span class="sx-attribute">r</span>=<span class="sx-string">"2.4"</span><span class="sx-tag">/&gt;</span>'],
    ['  <span class="sx-tag">&lt;path</span> <span class="sx-attribute">d</span>=<span class="sx-string">"M17 31c2 3 12 3 14 0"</span><span class="sx-tag">/&gt;</span>'],
    ['<span class="sx-tag">&lt;/svg&gt;</span>'],
]


def file_tab(b, name, colour="var(--px-md)"):
    return F.tab_row(b, '<span class="ad-tab is-selected" style="min-width: 0">' + ico(b, "photo", 13, colour)
                     + f'<span class="ad-tab-title">{esc(name)}</span></span>', end=False)


def img_bar(b, path, info, fit=True, zoom="62 %", svg_mode=None):
    if svg_mode is not None:
        control = b.xi("SegmentedControl", label="SVG view", options=["Code", "Split", "Preview"], value=svg_mode)
        control = f'<span style="width: 190px">{control}</span>'
    else:
        control = ""
    fitbox = (f'<span class="b3-mini"><span class="{"is-on" if fit else ""}">Fit</span><span class="{"" if fit else "is-on"}">100 %</span></span>'
              f'<span class="b3-zoom">{ico(b, "minus", 12)}<b>{esc(zoom)}</b>{ico(b, "plus", 12)}</span>')
    return (f'<div class="b3-imgbar"><span class="ad-secondary ad-muted ad-trunc">{esc(path)}</span><span class="ad-spacer" style="flex: 1"></span>'
            f'<span class="b3-info">{esc(info)}</span>{fitbox}{control}</div>')


def viewer(inner, checker=True):
    return f'<div class="b3-viewer{" b3-checker" if checker else ""}">{inner}</div>'


@board("Batch3-Images.dc.html", "F38.1 Images · a picture with Fit / 100 %, SVG in Split", "images",
       "F38 Images in the editor (the user's decision of 2026-11-26: as .md)\n\n"
       "• PNG, JPG, GIF, WebP, HEIC, TIFF, BMP and ICO open as a picture, not as text. The bar: the path, the size in pixels and on disk, Fit / 100 %, and − zoom +. "
       "⌘+ / ⌘− / ⌘0 zoom, a pinch zooms, the picture scrolls when larger than the pane. Transparent parts show a checkerboard.\n"
       "• Fit is the default: never larger than 100 %, so a small icon stays sharp in the middle. The choice is not kept; each opening starts at Fit.\n"
       "• SVG has Code / Split / Preview as .md: Split on a file's first open, the mode kept per file. The code is edited and saved as you type, the preview redrawn after each save.\n"
       "• The preview runs nothing: no scripts, no links followed, no remote or external files loaded (an SVG that refers to one says so in a chip).\n"
       "• A GIF shows its first frame with a play button (an animation never runs on its own, so a background tab costs no CPU).",
       w=1880, h=2 * 470)
def _images(b):
    def cards(b):
        png = island(file_tab(b, "hero-spring.png", "var(--px-c4)")
                     + img_bar(b, "public/img/hero-spring.png", "1600 × 900 · 214 KB")
                     + viewer(PICTURE.format(w=448, h=252, k="a")), 620, 400)
        icon = island(file_tab(b, "favicon-32.png", "var(--px-c4)")
                      + img_bar(b, "public/favicon-32.png", "32 × 32 · 1.1 KB", zoom="100 %")
                      + viewer(BAG.format(s=32)), 380, 400)
        svg = island(file_tab(b, "cart-bag.svg", "var(--px-c6)")
                     + img_bar(b, "resources/icons/cart-bag.svg", "48 × 48 · 0.6 KB", zoom="400 %", svg_mode="Split")
                     + '<div class="ft-split">' + F.code_html(SVG_SOURCE, start=1, caret=3) + viewer(BAG.format(s=192)) + "</div>", 780, 400)
        return (card("A picture: Fit (62 %), its size", png, 620) + card("A small icon: 100 % at Fit, never blown up", icon, 380)
                + card("SVG: Code / Split / Preview, the code on the left", svg, 780))
    return themes(b, cards, 470, 1880)


@board("Batch3-Images-States.dc.html", "F38.2 Images · too large, broken, an SVG with external parts, a GIF", "images",
       "F38 The states\n\n"
       "• A very large picture (more than 16 000 px on a side or 256 MB decoded) is shown as a reduced copy made off the main thread; the bar says so. The app never stalls on an image.\n"
       "• A file that is not a valid image: the reason and Open as Text (the editor's text view, read-only for a binary file, as now) and Show in Finder.\n"
       "• An SVG that refers to remote or other files: those parts are not drawn and a chip says how many; the rest is shown.\n"
       "• A GIF or an animated WebP: its first frame and a play button; the animation stops when the tab is hidden.",
       w=1880, h=2 * 400)
def _images_states(b):
    def cards(b):
        big = island(file_tab(b, "site-map-full.png", "var(--px-c4)")
                     + '<div class="b3-banner">' + ico(b, "info.circle", 13, "var(--text-link)")
                     + "Shown as a reduced copy: the picture is 21 000 × 14 000 (1.1 GB decoded).</div>"
                     + img_bar(b, "docs/site-map-full.png", "21 000 × 14 000 · 38 MB", zoom="3 %")
                     + viewer(PICTURE.format(w=300, h=169, k="b")), 470, 330)
        broken = island(file_tab(b, "logo@2x.png", "var(--px-c4)")
                        + img_bar(b, "public/img/logo@2x.png", "— · 12 KB", zoom="—")
                        + viewer('<div class="b3-problem">' + ico(b, "exclamationmark.triangle", 22, "var(--status-warning)")
                                 + "<b>This file is not a valid PNG image</b>It may be cut short or saved with the wrong name."
                                 + '<span style="display: flex; gap: 8px">' + b.xi("Button", "Open as Text", small=True)
                                 + b.xi("Button", "Show in Finder", small=True) + "</span></div>", checker=False), 420, 330)
        ext = island(file_tab(b, "badge.svg", "var(--px-c6)")
                     + img_bar(b, "resources/badge.svg", "120 × 40 · 2.3 KB", zoom="200 %", svg_mode="Preview")
                     + '<div style="padding: 6px 12px; border-bottom: 1px solid var(--separator)"><span class="ft-chip k-warning">2 external parts not loaded</span></div>'
                     + viewer(BAG.format(s=96)), 470, 330)
        gif = island(file_tab(b, "spinner.gif", "var(--px-c4)")
                     + img_bar(b, "public/img/spinner.gif", "64 × 64 · 18 frames · 9 KB", zoom="100 %")
                     + viewer('<div style="display: flex; flex-direction: column; align-items: center; gap: 10px">' + BAG.format(s=64)
                              + '<span class="ft-play" style="position: static; width: 22px; height: 22px">' + ico(b, "play.fill", 11) + "</span></div>"), 400, 330)
        return (card("Too large: a reduced copy", big, 470) + card("Not a valid image", broken, 420)
                + card("SVG with remote or external parts", ext, 470) + card("GIF: the first frame, play on a click", gif, 400))
    return themes(b, cards, 400, 1880)


# ---------- F40 project groups ----------

def group_rows(b, hover=None, ghost=None, drop_after=None, drop_header=None, lifted_group=None, skip_pinned=False):
    data = [
        ("Pinned", None, [("lumen-shop", "6 sessions · 3 running", "c6", True)]),
        ("Clients", 3, [("quill-cms", "3 sessions · 1 running", "c7", False), ("atlas-billing", "no sessions", "c2", False),
                        ("brook-admin", "2 sessions", "c1", False)]),
        ("Internal", 2, [("orbit-docs", "2 sessions · 1 finished", "c5", False), ("tide-tools", "no sessions", "c3", False)]),
        ("Projects", None, [("sandbox", "1 session", "c8", False), ("mercury-mail", "2 sessions", "c1", False)]),
    ]
    out = ""
    for name, count, rows in data[1:] if skip_pinned else data:
        if drop_header == name:
            out += '<div class="b3-drop"></div>'
        cls = ("is-hover" if hover == name else "") + (" is-drop" if lifted_group is None and drop_after == ("#" + name) else "")
        head = sect(name, count, cls)
        body = ""
        for pname, detail, colour, pinned in rows:
            r = row(b, pname, detail, colour, pinned=pinned, selected=pname == "lumen-shop", hover=pname == hover)
            body += f'<div class="b3-ghost">{r}</div>' if pname == ghost else r
            if drop_after == pname:
                body += '<div class="b3-drop"></div>'
        block = head + body
        out += f'<div class="b3-ghost">{block}</div>' if lifted_group == name else block
    return out


@board("Batch3-Project-Groups.dc.html", "F40.1 Groups of projects · new, move a project, its menu", "groups",
       "F40 Groups of projects in the app (the user's decision of 2026-11-26)\n\n"
       "• New Group… is in the projects island's \"+\" menu, the project's menu (Move to Group ▸ New Group…) and the Project menu of the menu bar. A new group appears with its name field open; Return keeps it, Esc cancels.\n"
       "• A project moves into a group from its menu (Move to Group ▸ the groups, New Group…, No Group) or by dragging its row onto a group: the group's header lights up and the accent line shows the place. Dragging between groups is no longer refused (phase 16 allowed only within a section); into Pinned it pins.\n"
       "• \"Projects\" is the projects without a group; Pinned stays first. A project is in one group at most.\n"
       "• Groups and their order live in AIDesk's store; groups that came from projects.json are kept as they are, nothing is duplicated.",
       w=1500, h=2 * 500)
def _project_groups(b):
    def cards(b):
        sub = menu(b, [("Clients", dict(lead=ico(b, "checkmark", 12))), ("Internal", dict(lead='<span style="width: 12px"></span>', hover=True)),
                       "-", ("New Group…", {}), ("No Group", {})], 228, 112, 170)
        main = menu(b, [("Rename…", {}), ("Pin Project", {}), ("Move Up", dict(kbd="⇧⌥⌘↑")), ("Move Down", dict(kbd="⇧⌥⌘↓")), "-",
                        ("Move to Group", dict(chev=True, hover=True)), "-", ("Hide Project", {}), ("Hide Until…", dict(chev=True))], 40, 40, 200)
        with_menu = frame(projects(b, group_rows(b, hover="quill-cms")) + main + sub, 420, 440)
        new = (sect("Pinned") + row(b, "lumen-shop", "6 sessions · 3 running", "c6", pinned=True, selected=True)
               + '<div style="padding: 4px 8px">' + b.xi("Field", value="Design", focused=True) + "</div>"
               + group_rows(b, skip_pinned=True))
        lift = ('<div class="b3-lift" style="left: 22px; top: 326px; width: 222px">' + row(b, "sandbox", "1 session", "c8") + "</div>")
        dragging = frame(projects(b, group_rows(b, ghost="sandbox", drop_after="tide-tools")) + lift, 250, 440)
        return (card("The project's menu: Move to Group ▸", with_menu, 420) + card("New Group…: the name field", projects(b, new), 250)
                + card("Dragging sandbox into Internal", dragging, 250))
    return themes(b, cards, 500, 1500)


@board("Batch3-Group-Order.dc.html", "F40.2 Groups of projects · the group's menu, dragging a group, deleting", "groups",
       "F40 A group's own actions\n\n"
       "• A right click on a group's header: Rename Group…, Move Group Up / Down, New Group…, Delete Group….\n"
       "• Dragging a header moves the whole group with its projects; the line shows where it lands (between groups only; Pinned stays first, Projects last). The order is kept across restarts.\n"
       "• Delete Group… asks once: its projects move to Projects; nothing is closed or stopped. An empty group is deleted without asking.\n"
       "• A click on a header still folds the group as now.",
       w=1400, h=2 * 500)
def _group_order(b):
    def cards(b):
        gmenu = menu(b, [("Rename Group…", {}), ("Move Group Up", dict(muted=True)), ("Move Group Down", dict(hover=True)), "-",
                         ("New Group…", {}), "-", ("Delete Group…", {})], 120, 96, 190)
        with_menu = frame(projects(b, group_rows(b, hover="Clients")) + gmenu, 330, 440)
        lift = ('<div class="b3-lift" style="left: 22px; top: 330px; width: 222px">' + sect("Clients", 3)
                + row(b, "quill-cms", "3 sessions · 1 running", "c7") + '<div style="height: 6px"></div></div>')
        drag = frame(projects(b, group_rows(b, lifted_group="Clients", drop_header="Projects")) + lift, 250, 440)
        sheet = ('<div class="rq-sheet" style="width: 320px"><h3>Delete the group “Clients”?</h3>'
                 '<p>Its 3 projects move to Projects. No project, session or file is closed or deleted.</p>'
                 '<div class="rq-sheet-end">' + b.xi("Button", "Cancel") + b.xi("Button", "Delete Group", prominent=True) + "</div></div>")
        return (card("The group's menu", with_menu, 330) + card("Dragging Clients below Internal", drag, 250)
                + card("Delete Group…", sheet, 360))
    return themes(b, cards, 500, 1400)


# ---------- F43 In Work ----------

ALL = [("lumen-shop", "6 sessions · 3 running", "c6"), ("quill-cms", "3 sessions · 1 running", "c7"),
       ("atlas-billing", "no sessions", "c2"), ("orbit-docs", "2 sessions · 1 finished", "c5"),
       ("harbor-api", "4 sessions · 1 waiting", "c4"), ("sandbox", "1 session", "c8")]
WORK = ["lumen-shop", "harbor-api", "orbit-docs"]


def find(name):
    return next(p for p in ALL if p[0] == name)


def projects_tab(b, star=False, hover=None, target=False, drag=False):
    rows = sect("Clients", 3)
    for name, detail, colour in ALL:
        trail = ""
        if star and (name in WORK or name == hover):
            on = name in WORK
            trail = f'<span class="b3-star{" is-on" if on else ""}">{ico(b, "star.fill" if on else "star", 13)}</span>'
        r = row(b, name, detail, colour, selected=name == "lumen-shop", hover=name == hover, trail=trail)
        rows += f'<div class="b3-ghost">{r}</div>' if drag and name == "quill-cms" else r
        if name == "atlas-billing":
            rows += sect("Projects")
    head = f'<div class="b3-head">{seg([("Projects", None), ("In Work", 3)], 0, 1 if target else None)}</div>'
    return projects(b, rows, head=head, height=360)


def work_tab(b, trail="star", extra="", head_extra="", empty=False, foot=""):
    rows = ""
    if empty:
        rows = ('<div class="b3-empty">' + ico(b, "star", 18, "var(--text-muted)")
                + "<span>Nothing in work yet.</span><span>Add the day's projects from a project's menu (A: its ☆; B: Edit…; C: + on a suggestion).</span></div>")
    for name in ([] if empty else WORK):
        _, detail, colour = find(name)
        tr = {"star": f'<span class="b3-star is-on">{ico(b, "star.fill", 13)}</span>',
              "x": f'<span class="b3-x">{ico(b, "xmark", 10)}</span>', "": ""}[trail]
        rows += row(b, name, detail, colour, selected=name == "lumen-shop", trail=tr)
    head = (f'<div class="b3-head">{seg([("Projects", None), ("In Work", 0 if empty else 3)], 1)}{head_extra}</div>')
    return projects(b, rows + extra, head=head, height=360, foot=foot)


@board("Batch3-In-Work.dc.html", "F43 Projects / In Work · A a star, B pick for the day, C added + suggested", "work",
       "F43 The day's projects (the user's request of 2026-11-26; the way to add and remove is chosen here)\n\n"
       "Common to all: the projects island gets two tabs, Projects (as now) and In Work (the day's projects, a flat list in its own order, dragged as Projects). "
       "⌃⌘1 / ⌃⌘2 switch them; the choice is kept. Attention, Hide Until…, Pinned and the badges behave the same in both. A project's menu has Add to In Work / Remove from In Work.\n\n"
       "• A · a star: hover a project's row and its ☆ appears; a click adds it (★ stays shown), a click on ★ removes it — in either tab. The list stays until you remove a project.\n"
       "• B · pick for the day: In Work has Edit… with a check list of every project (a search field on top); dragging a row from Projects onto the \"In Work\" tab adds it; × on a row removes it.\n"
       "• C · added + suggested: what you added (menu, or dragging onto the tab) stays; under it, \"Suggested\" lists projects with a running or waiting agent that are not in the list yet, with + to keep one. "
       "The tab's menu has Clear In Work, and an option \"Start each day empty\" (off by default).",
       w=2120, h=2 * 470)
def _in_work(b):
    def cards(b):
        a = (card("A · Projects: ☆ on hover, ★ for the day's", projects_tab(b, star=True, hover="atlas-billing"), 250)
             + card("A · In Work", work_tab(b), 250))
        lift = ('<div class="b3-lift" style="left: 120px; top: 22px; width: 200px">' + row(b, "quill-cms", "3 sessions · 1 running", "c7") + "</div>")
        checks = "".join(
            f'<div class="px-item{" is-hover" if name == "quill-cms" else ""}"><span class="b3-check{" is-on" if name in WORK else ""}">'
            + (ico(b, "checkmark", 10) if name in WORK else "") + f'</span><span class="ad-trunc">{esc(name)}</span></div>'
            for name, _, _ in ALL)
        picker = (f'<div class="px-pop" style="left: 150px; top: 150px; width: 220px"><div class="px-pop-head">'
                  + b.xi("Field", search=True, placeholder="Filter projects", focused=True) + f"</div>{checks}</div>")
        edit = '<span class="ft-link" style="font-size: 12px; white-space: nowrap">Edit…</span>'
        b_cards = (card("B · dragging quill-cms onto “In Work”", frame(projects_tab(b, target=True, drag=True) + lift, 250, 380), 250)
                   + card("B · In Work: Edit… and × on a row", frame(work_tab(b, trail="x", head_extra=edit) + picker, 380, 380), 380))
        suggested = (sect("Suggested") + row(b, "quill-cms", "1 running", "c7", trail=f'<span class="b3-plus">{ico(b, "plus", 10)}</span>', hover=True)
                     + row(b, "sandbox", "1 waiting", "c8", trail=f'<span class="b3-plus">{ico(b, "plus", 10)}</span>'))
        tmenu = menu(b, [("Clear In Work", {}), "-", ("Start Each Day Empty", dict(lead='<span style="width: 12px"></span>'))], 60, 46, 200)
        c_cards = (card("C · In Work: added + Suggested", work_tab(b, trail="", extra=suggested), 250)
                   + card("C · the tab's menu", frame(work_tab(b, trail="") + tmenu, 280, 380), 280))
        empty = card("Empty (all variants)", work_tab(b, empty=True), 250)
        return a + b_cards + c_cards + empty
    return themes(b, cards, 470, 2120)


# ---------- F44 many groups and tabs ----------

G44 = [
    ("API", F.GROUP_COLOURS[1][1], [("claude", "Checkout totals", "working"), ("codex", "Refund webhook", "idle"),
                                     ("claude", "Coupon rounding", "finished"), ("codex", "Rate limits", "idle"),
                                     ("shell", "API server", "running"), ("claude", "OpenAPI pass", "idle")]),
    ("Docs", F.GROUP_COLOURS[4][1], [("claude", "Release notes", "waiting"), ("codex", "README pass", "finished"), ("claude", "Changelog", "idle")]),
    ("Billing", F.GROUP_COLOURS[2][1], [("codex", "Invoice PDF", "working"), ("claude", "Tax rules", "idle"), ("codex", "Dunning", "idle"), ("shell", "Queue", "running")]),
    ("Search", F.GROUP_COLOURS[3][1], [("claude", "Index rebuild", "idle"), ("codex", "Facets", "finished"), ("claude", "Synonyms", "idle")]),
    ("Mobile", F.GROUP_COLOURS[5][1], [("claude", "Push tokens", "waiting"), ("codex", "Deep links", "idle"), ("claude", "App review", "idle"), ("codex", "Crash fix", "idle")]),
    ("Infra", F.GROUP_COLOURS[7][1], [("shell", "Deploy dry run", "running"), ("codex", "Terraform plan", "idle"), ("claude", "Backups", "idle")]),
    ("Admin", F.GROUP_COLOURS[6][1], [("claude", "Roles", "idle"), ("codex", "Audit log", "idle"), ("claude", "Exports", "idle"), ("codex", "Filters", "finished")]),
    ("QA", F.GROUP_COLOURS[8][1], [("codex", "Flaky tests", "waiting"), ("claude", "E2E cart", "idle"), ("codex", "Snapshot fix", "idle")]),
    ("Design", F.GROUP_COLOURS[0][1], [("claude", "Tokens", "idle"), ("claude", "Dark theme", "idle"), ("codex", "Icons", "idle")]),
    ("Data", F.GROUP_COLOURS[1][1], [("codex", "Migrations", "idle"), ("claude", "Seeders", "idle"), ("codex", "Reports", "idle")]),
    ("Legacy", F.GROUP_COLOURS[2][1], [("claude", "PHP 8.4", "idle"), ("codex", "Deprecations", "idle"), ("claude", "Cleanup", "idle")]),
]
UNGROUPED = [("shell", "Dev server", "running"), ("claude", "Scratch", "idle"), ("codex", "Quick question", "idle")]
TOTAL = sum(len(g[2]) for g in G44) + len(UNGROUPED)
RANK = {"waiting": 3, "finished": 2, "working": 1, "running": 1}


def urgent(tabs):
    best = max(tabs, key=lambda t: RANK.get(t[2], 0))
    return best[2] if best[2] in ("waiting", "finished") else None


def dot(b, state):
    return b.xi("StatusDot", state=state, unread=True) if state else ""


def tabs_of(b, tabs, selected=None, width=150, limit=None):
    out = ""
    for agent, title, state in tabs[:limit]:
        out += F.tab(b, agent, title, state, selected=title == selected, size=14, logo=True, width=width)
    return out


def ws(b, strip, body_left="", width=1080, height=330, overlay="", extra_rows=""):
    header = F.pane_header(b, "Claude Code · Checkout totals", "working", "working · 3m 12s")
    body = f'<div class="b3-body">{body_left}<div style="flex: 1; display: flex; flex-direction: column; min-width: 0">{header}<div class="b3-term"></div></div></div>'
    return f'<div class="b3-ws" style="width: {width}px; height: {height}px">{strip}{extra_rows}{body}{overlay}</div>'


def chips_all(b, active="API", expand_active=True):
    out = ""
    for name, colour, tabs in G44:
        if name == active and expand_active:
            out += F.group_chip(b, name, colour) + F.grouped(b, colour, tabs_of(b, tabs, "Checkout totals", 140))
        else:
            out += F.group_chip(b, name, colour, count=len(tabs), waiting=urgent(tabs) == "waiting")
    return out


def v44a(b):
    pills = ""
    for name, colour, tabs in G44:
        on = name == "API"
        pills += (f'<span class="b3-gpill{" is-on" if on else ""}">{F.gdot(colour)}{esc(name)}'
                  f'<span class="b3-n">{len(tabs)}</span>{dot(b, urgent(tabs))}</span>')
    pills += f'<span class="b3-gpill">Other<span class="b3-n">{len(UNGROUPED)}</span></span>'
    groups_row = f'<div class="b3-grow">{pills}</div>'
    strip = F.tab_row(b, tabs_of(b, G44[0][2], "Checkout totals", 160), count=TOTAL)
    return ws(b, groups_row + strip)


def v44b(b):
    switch = (f'<span class="b3-switch">{F.gdot(G44[0][1])}API<span class="b3-n">6 of {TOTAL}</span>'
              f'{ico(b, "chevron.up.chevron.down", 11)}</span>')
    strip = F.tab_row(b, switch + tabs_of(b, G44[0][2], "Checkout totals", 150, limit=5), count=TOTAL)
    items = ""
    for name, colour, tabs in G44[:9]:
        items += (f'<div class="px-item{" is-hover" if name == "Docs" else ""}"><span class="ft-gchip" style="margin: 0; padding: 0; height: auto">{F.gdot(colour)}</span>'
                  f'<span class="ad-trunc">{esc(name)}</span>{dot(b, urgent(tabs))}<span class="px-end">{len(tabs)}</span></div>')
    items += '<div class="px-sep"></div>' + X.pop_item(b, "Other (no group)", end=str(len(UNGROUPED))) + X.pop_item(b, "All Tabs", kbd="⌘E")
    pop = (f'<div class="px-pop" style="left: 8px; top: 34px; width: 230px; z-index: 6"><div class="px-pop-head">'
           + b.xi("Field", search=True, placeholder="Filter groups", focused=True) + f"</div>{items}</div>")
    return ws(b, strip, overlay=pop)


def v44c(b):
    rows = ('<div style="padding: 6px 6px 4px">' + b.xi("Field", search=True, placeholder="Filter tabs") + "</div>"
            + '<div style="flex: 1; overflow: hidden; padding-bottom: 6px">')
    for name, colour, tabs in G44[:4]:
        is_open = name in ("API", "Docs")
        rows += (f'<div class="b3-vhead">{ico(b, "chevron.down" if is_open else "chevron.right", 9)}{F.gdot(colour)}{esc(name)}'
                 f'{dot(b, None if is_open else urgent(tabs))}<span class="b3-n">{len(tabs)}</span></div>')
        if is_open:
            for agent, title, state in tabs[:6]:
                rows += (f'<div class="b3-vrow{" is-on" if title == "Checkout totals" else ""}">' + b.xi("StatusDot", state=state)
                         + F.agent_mark(agent, 13, logo=agent != "shell") + f'<span class="ad-trunc">{esc(title)}</span></div>')
    rows += "</div>"
    side = f'<div class="b3-vt">{rows}</div>'
    strip = (f'<div class="ft-tabrow"><span class="ft-iconbtn is-on">{ico(b, "sidebar.left", 13)}</span>'
             f'<span style="margin-left: 8px; font-size: 12px; color: var(--text-secondary)">Tabs in a column · ⌃⌘T</span>{F.tab_row_end(b, TOTAL)}</div>')
    return ws(b, strip, body_left=side, height=690)


def v44d(b):
    strip = F.tab_row(b, chips_all(b), count=TOTAL)
    return ws(b, strip)


def v44e(b):
    cols = ""
    for name, colour, tabs in G44[:6]:
        cards_html = ""
        for agent, title, state in tabs[:4]:
            cards_html += (f'<div class="b3-ovcard{" is-on" if title == "Checkout totals" else ""}"><span style="display: flex; align-items: center; gap: 6px">'
                           + b.xi("StatusDot", state=state) + F.agent_mark(agent, 13, logo=agent != "shell")
                           + f'<span class="ad-trunc">{esc(title)}</span></span><span class="ft-sub">{esc(state)}</span></div>')
        more = f'<span class="ft-sub" style="font-size: 11px; color: var(--text-secondary)">+{len(tabs) - 4} more</span>' if len(tabs) > 4 else ""
        cols += (f'<div class="b3-ovcol"><div class="b3-gtitle">{F.gdot(colour)}{esc(name)}<span class="b3-n">{len(tabs)}</span></div>'
                 f'{cards_html}{more}</div>')
    over = (f'<div class="b3-ov"><div style="display: flex; align-items: center; gap: 10px"><b>lumen-shop · {TOTAL} tabs in {len(G44)} groups</b>'
            f'<span style="width: 260px">' + b.xi("Field", search=True, placeholder="Filter tabs", focused=True) + "</span>"
            f'<span style="margin-left: auto; font-size: 11px; color: var(--text-secondary)">⇧⌘\\ or Esc closes</span></div>'
            f'<div class="b3-ovcols">{cols}</div></div>')
    return ws(b, F.tab_row(b, chips_all(b), count=TOTAL), overlay=over)


V44 = [
    ("A · two rows: the groups above, the chosen group's tabs below", v44a),
    ("B · a group switcher before the tabs; the strip shows one group", v44b),
    ("C · tabs in a column: groups fold, a filter on top (⌃⌘T shows or hides it)", v44c),
    ("D · one group open at a time: the others collapse into chips with their count and a waiting dot", v44d),
    ("E · an overview of all groups (⇧⌘\\), as Safari's tab overview", v44e),
]


@board("Batch3-Many-Tabs-1.dc.html", "F44.1 Many groups and tabs · A two rows, B a group switcher, C a column", "many",
       f"F44 A project with many groups and tabs (the user's request of 2026-11-26): {len(G44)} groups and {TOTAL} tabs in the fixture.\n\n"
       "• A · two rows: a row of the groups (colour, name, count, the dot of a waiting agent), below it only the chosen group's tabs. One click to switch a group; the second row is as now. Costs 30 pt of height.\n"
       "• B · a group switcher: the strip shows one group; the button before the tabs (or ⌃⌘G) lists the groups with their counts and waiting dots, a filter on top. The quietest; other groups are one click away but not seen.\n"
       "• C · tabs in a column: a 230 pt column at the workspace's left; groups fold; every tab is a row with its dot and logo; a filter on top. Sees the most at once; costs width (the terminal loses about 28 columns). ⌃⌘T shows or hides it; hidden, the strip is as now.\n\n"
       "In every variant ⌘1…9, Show Next / Previous Tab, All N (⌘E) and Attention keep working, and a waiting agent in a group you do not see is still shown by its dot.",
       w=2 * 1080 + 80 + 44, h=2 * 800)
def _many_1(b):
    def cards(b):
        return ('<div style="display: flex; flex-direction: column; gap: 14px">'
                + card(esc(V44[0][0]), v44a(b)) + card(esc(V44[1][0]), v44b(b)) + "</div>"
                + card(esc(V44[2][0]), v44c(b)))
    return themes(b, cards, 800, 2 * 1080 + 80 + 44)


@board("Batch3-Many-Tabs-2.dc.html", "F44.2 Many groups and tabs · D one group open, E an overview", "many",
       "F44 continued\n\n"
       "• D · one group open at a time: opening a group collapses the others into chips (count, waiting dot, a tooltip with the tabs). Closest to today's strip; with 11 groups the chips alone take about 700 pt, so the strip scrolls at its edges.\n"
       "• E · an overview: ⇧⌘\\ (or a button by All N) shows every group as a column of cards with each tab's state; type to filter; a click or Return opens the tab; Esc closes. The strip stays as now. "
       "It can go together with A, B or D.\n\n"
       "Choose one variant (or one plus E).",
       w=2 * 1080 + 80 + 44, h=2 * 420)
def _many_2(b):
    def cards(b):
        return card(esc(V44[3][0]), v44d(b)) + card(esc(V44[4][0]), v44e(b))
    return themes(b, cards, 420, 2 * 1080 + 80 + 44)


GROUPS = [
    ("images", "F38 Images in the editor"),
    ("groups", "F40 Groups of projects in the app"),
    ("work", "F43 Projects / In Work"),
    ("many", "F44 Many groups and tabs in one project · five variants"),
]


def main():
    canvas_path = ROOT / "canvas.json"
    canvas = json.loads(canvas_path.read_text(encoding="utf-8"))
    for name in [k for k, v in canvas["boards"].items() if v.get("page") == PAGE]:
        del canvas["boards"][name]
    canvas["order"] = [n for n in canvas["order"] if n in canvas["boards"]]
    canvas["notes"] = {k: v for k, v in canvas["notes"].items() if v.get("page") != PAGE}
    canvas["pages"] = [p for p in canvas["pages"] if p["id"] != PAGE] + [{"id": PAGE, "name": "Batch 3 · phase 22"}]
    canvas["launch"] = {"view": "canvas", "page": PAGE}
    y = 0
    for group, label in GROUPS:
        members = [bd for bd in BOARDS if bd["group"] == group]
        canvas["notes"][f"b3-group-{group}"] = {"x": 0, "y": y - 260, "text": label, "kind": "title1",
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
            canvas["notes"][f"b3-note-{bd['file'][:-8]}"] = {"x": x, "y": y + bd["h"] + 40, "w": 900, "maxH": 640, "text": bd["note"],
                                                             "size": "m", "fill": "gray", "page": PAGE}
            x += bd["w"] + 80
        y += max(m["h"] for m in members) + 40 + 640 + 260 + 120
    canvas_path.write_text(json.dumps(canvas, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"{len(BOARDS)} batch 3 boards written")


if __name__ == "__main__":
    main()
