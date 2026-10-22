#!/usr/bin/env python3
"""Writes tokens.css from design/system/tokens.json, laid out as the Design System
type compiles it ("tokens.css as compiled" in its format.md).

The file is generated: it is not kept in the repository. It is written into the
publish folder (or any folder) so the component previews and the prototype's
installed copy can read the tokens as CSS custom properties.

Usage:
    python3 design/scripts/tokens_css.py [tokens.json] > tokens.css
Python 3.9, standard library only.
"""

import json
import pathlib
import sys

DEFAULT = pathlib.Path(__file__).resolve().parents[1] / "system" / "tokens.json"


def value_in(token, theme, first):
    value = token["value"]
    if isinstance(value, dict):
        value = value.get(theme, value.get(first))
    if isinstance(value, str) and value.startswith("{") and value.endswith("}"):
        return f"var(--{value[1:-1]})"
    return value


def compile_css(data):
    themes = [t["id"] for t in data["color"]["themes"]]
    first = themes[0]
    themed = list(data["color"]["tokens"]) + list(data.get("shadow", {}).get("tokens", []))
    lines = [f"/* {data['name']} — generated from tokens.json */"]
    lines.append(f':root, [data-theme="{first}"] {{')
    lines += [f"  --{t['name']}: {value_in(t, first, first)};" for t in themed]
    lines.append("}")
    for theme in themes[1:]:
        lines.append(f'[data-theme="{theme}"] {{')
        lines += [f"  --{t['name']}: {value_in(t, theme, first)};" for t in themed]
        lines.append("}")
    lines.append(":root {")
    for family, content in data.items():
        if family in ("name", "version", "color", "type", "shadow", "meta") or not isinstance(content, dict):
            continue
        lines += [f"  --{t['name']}: {t['value']};" for t in content.get("tokens", [])]
    for key, stack in data["type"]["families"].items():
        lines.append(f"  --font-{key}: {stack};")
    lines.append("}")
    for group in data["type"]["groups"]:
        for style in group["styles"]:
            family = style.get("family", group["family"])
            lines.append(
                f".{style['name']} {{ font-family: var(--font-{family}); font-size: {style['fontSize']}; "
                f"line-height: {style['lineHeight']}; font-weight: {style['fontWeight']}; }}"
            )
    return "\n".join(lines) + "\n"


def main(argv):
    path = pathlib.Path(argv[0]) if argv else DEFAULT
    sys.stdout.write(compile_css(json.loads(path.read_text(encoding="utf-8"))))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
