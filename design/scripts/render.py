#!/usr/bin/env python3
"""Renders prototype boards locally to PNG, in the light and the dark theme,
before they are published (phase 21; phases 15 and 16 used a throwaway copy).

A small stand-in of the Design canvas runtime: the board's `{{holes}}` are
filled from its `VALUES` (and `theme`), each `<x-import
component-from-global-scope="AIDesk.X">` becomes the system component with its
attributes as props (kebab-case to camelCase, holes as values) and its
children, and the page is drawn by headless Chrome with the system's
`tokens.css`, `bundle.css`, `bundle.js` and React 18. Not the claude.ai viewer:
a check of the boards' own markup before publishing.

Usage:
    python3 design/scripts/render.py <react dir> <out dir> Board.dc.html [...]
<react dir> holds react.production.min.js and react-dom.production.min.js
(React 18.3.1 UMD). Python 3.9, standard library only; needs Google Chrome.
"""

import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
DESIGN = HERE.parent
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
# AIDESK_RENDER_SCALE=2 draws the boards as a Retina screen shows them.
SCALE = os.environ.get("AIDESK_RENDER_SCALE", "1")

STAND_IN = r"""
<script>
(function () {
  var A = window.AIDesk, h = React.createElement;
  function camel(name) { return name.replace(/-([a-z])/g, function (_, c) { return c.toUpperCase(); }); }
  function fill(text) {
    var whole = /^\{\{(\w+)\}\}$/.exec(text);
    if (whole) return VALS[whole[1]];
    return text.replace(/\{\{(\w+)\}\}/g, function (_, k) { return VALS[k]; });
  }
  function styleObject(text) {
    var out = {};
    text.split(';').forEach(function (part) {
      var i = part.indexOf(':');
      if (i < 0) return;
      var key = part.slice(0, i).trim(), value = part.slice(i + 1).trim();
      if (!key) return;
      out[key.indexOf('--') === 0 ? key : camel(key)] = value;
    });
    return out;
  }
  function convert(node, key) {
    if (node.nodeType === 3) return fill(node.nodeValue);
    if (node.nodeType !== 1) return null;
    var svg = node.namespaceURI === 'http://www.w3.org/2000/svg';
    var tag = svg ? node.tagName : node.tagName.toLowerCase();
    if (tag === 'helmet' || tag === 'script') return null;
    var kids = [];
    node.childNodes.forEach(function (c, i) { var k = convert(c, i); if (k !== null && k !== '') kids.push(k); });
    var props = { key: key };
    var style = null;
    for (var i = 0; i < node.attributes.length; i++) {
      var a = node.attributes[i];
      if (a.name === 'component-from-global-scope') continue;
      var value = fill(a.value);
      if (a.name === 'style') { style = typeof value === 'string' ? styleObject(value) : value; continue; }
      if (tag === 'x-import') props[camel(a.name)] = value;
      else if (a.name === 'class') props.className = value;
      else if (a.name === 'for') props.htmlFor = value;
      else props[a.name] = value;
    }
    if (tag === 'x-import') {
      var name = node.getAttribute('component-from-global-scope').replace(/^AIDesk\./, '');
      var comp = A[name];
      if (!comp) return h('div', { key: key, style: { color: 'red' } }, 'missing ' + name);
      var el = h(comp, props, kids.length ? kids : undefined);
      if (style && typeof node.getAttribute('style') === 'string' && !/^\{\{/.test(node.getAttribute('style'))) {
        return h('div', { key: key, style: style }, el);
      }
      if (style) props.style = style;
      return h(comp, props, kids.length ? kids : undefined);
    }
    if (style) props.style = style;
    return h(tag, props, kids.length ? kids : undefined);
  }
  var dc = document.querySelector('x-dc');
  var root = document.createElement('div');
  var tree = [];
  dc.childNodes.forEach(function (c, i) { var k = convert(c, i); if (k !== null) tree.push(k); });
  dc.querySelectorAll('helmet style').forEach(function (s) { document.head.appendChild(s.cloneNode(true)); });
  dc.replaceWith(root);
  ReactDOM.createRoot(root).render(tree);
})();
</script>
"""


def board_parts(text):
    body = re.search(r"<x-dc>.*</x-dc>", text, re.S).group(0)
    values = json.loads(re.search(r"const VALUES = (.*?);\nclass Component", text, re.S).group(1))
    props = json.loads(re.search(r"data-props='(.*?)'", text, re.S).group(1))
    return body, values, props["$preview"]["width"], props["$preview"]["height"]


def page(board_text, theme, assets):
    body, values, w, h = board_parts(board_text)
    values.update(theme=theme, yes=True, no=False)
    return w, h, f"""<!doctype html><html lang="en"><head><meta charset="utf-8">
<link rel="stylesheet" href="{assets}/tokens.css"><link rel="stylesheet" href="{assets}/bundle.css">
<script src="{assets}/react.production.min.js"></script><script src="{assets}/react-dom.production.min.js"></script>
<script src="{assets}/bundle.js"></script><style>body{{margin:0}}</style></head><body>
{body}
<script>var VALS = {json.dumps(values, ensure_ascii=False)};</script>{STAND_IN}</body></html>"""


def main():
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    react, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    work = pathlib.Path(tempfile.mkdtemp(prefix="aidesk-render-"))
    css = subprocess.run([sys.executable, str(HERE / "tokens_css.py")], capture_output=True, text=True, check=True).stdout
    (work / "tokens.css").write_text(css, encoding="utf-8")
    for name in ("bundle.css", "bundle.js"):
        (work / name).write_bytes((DESIGN / "system" / "components" / name).read_bytes())
    for name in ("react.production.min.js", "react-dom.production.min.js"):
        (work / name).write_bytes((react / name).read_bytes())
    for arg in sys.argv[3:]:
        path = pathlib.Path(arg)
        if not path.exists():
            path = DESIGN / "prototype" / arg
        for theme in ("light", "dark"):
            w, h, html = page(path.read_text(encoding="utf-8"), theme, ".")
            src = work / f"{path.stem}-{theme}.html"
            src.write_text(html, encoding="utf-8")
            png = out / f"{path.name.replace('.dc.html', '')}-{theme}.png"
            subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", f"--force-device-scale-factor={SCALE}",
                            "--allow-file-access-from-files", f"--window-size={w},{h}", "--virtual-time-budget=3000",
                            f"--screenshot={png}", src.as_uri()], capture_output=True, check=True, timeout=120)
            print(png)


if __name__ == "__main__":
    main()
