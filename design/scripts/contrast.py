#!/usr/bin/env python3
"""Checks the contrast of every pair the usage notes of design/system/tokens.json name.

A colour token's usage note names the grounds it is used on in one or more
sentences of this form (token names in backticks):

    Text on `island`, `inset` and `frame`.          WCAG text, at least 4.5:1
    Large text on `island`.                          text of 24 px, or bold 19 px, at least 3:1
    Mark on `island`.                                icons, status dots, control borders, focus rings: 3:1
    Terminal text on `terminal-background`.          at least 7:1
    Ground on `frame`.                               an island against the window frame: 1.18:1

Each pair is checked in every theme of the file. A colour with alpha is laid
over its ground first. A pair kept below its threshold on purpose says so in
the same sentence with "(below on purpose)"; it is listed but does not fail.

Usage:
    python3 design/scripts/contrast.py [design/system/tokens.json] [--quiet]
Exit status 1 when a pair fails. Python 3.9, standard library only.
"""

import json
import pathlib
import re
import sys

THRESHOLDS = {
    "text": 4.5,
    "large text": 3.0,
    "mark": 3.0,
    "terminal text": 7.0,
    "ground": 1.18,
}

SENTENCE = re.compile(
    r"(?P<kind>Terminal text|Large text|Text|Mark|Ground) on (?P<grounds>(?:`[A-Za-z0-9_.-]+`(?:, | and | or |,? and )?)+)"
    r"(?P<rest>[^.]*)\.",
)
TOKEN = re.compile(r"`([A-Za-z0-9_.-]+)`")


def channels(hex_value):
    """`#rgb`, `#rrggbb` or `#rrggbbaa` → (r, g, b, a) with r, g, b in 0…255 and a in 0…1."""
    digits = hex_value.strip().lstrip("#")
    if len(digits) in (3, 4):
        digits = "".join(c * 2 for c in digits)
    if len(digits) not in (6, 8):
        raise ValueError(f"not a hex colour: {hex_value}")
    r, g, b = (int(digits[i : i + 2], 16) for i in (0, 2, 4))
    a = int(digits[6:8], 16) / 255 if len(digits) == 8 else 1.0
    return r, g, b, a


def over(top, ground):
    """`top` laid over the opaque `ground`, as a `#rrggbb` string."""
    r, g, b, a = channels(top)
    gr, gg, gb, _ = channels(ground)
    mix = [round(c * a + d * (1 - a)) for c, d in ((r, gr), (g, gg), (b, gb))]
    return "#" + "".join(f"{c:02x}" for c in mix)


def luminance(hex_value):
    def linear(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    r, g, b, _ = channels(hex_value)
    return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)


def ratio(foreground, ground):
    """The WCAG 2 contrast ratio of two colours; an alpha foreground is laid over the ground."""
    if len(foreground.lstrip("#")) == 8:
        foreground = over(foreground, ground)
    high, low = sorted((luminance(foreground), luminance(ground)), reverse=True)
    return (high + 0.05) / (low + 0.05)


def resolve(tokens, name, theme, first_theme, depth=0):
    """The value of a colour token in a theme, following `{alias}` values."""
    if depth > 16:
        raise ValueError(f"alias chain too deep at {name}")
    value = tokens[name]["value"]
    if isinstance(value, dict):
        value = value.get(theme, value.get(first_theme))
    if isinstance(value, str) and value.startswith("{") and value.endswith("}"):
        return resolve(tokens, value[1:-1], theme, first_theme, depth + 1)
    return value


def pairs(tokens):
    """(foreground, ground, kind, below on purpose) for every sentence of every usage note."""
    for name, token in tokens.items():
        for match in SENTENCE.finditer(token.get("usage", "")):
            kind = match.group("kind").lower()
            exempt = "below on purpose" in match.group("rest")
            for ground in TOKEN.findall(match.group("grounds")):
                yield name, ground, kind, exempt


def check(path, quiet=False):
    data = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    themes = [t["id"] for t in data["color"]["themes"]]
    tokens = {t["name"]: t for t in data["color"]["tokens"]}
    failures, checked, problems = [], 0, []
    for name, ground, kind, exempt in pairs(tokens):
        if ground not in tokens:
            problems.append(f"{name}: the note names `{ground}`, which is not a colour token")
            continue
        for theme in themes:
            fg = resolve(tokens, name, theme, themes[0])
            bg = resolve(tokens, ground, theme, themes[0])
            value = ratio(fg, bg)
            needed = THRESHOLDS[kind]
            ok = value >= needed - 0.005
            checked += 1
            line = f"{theme:5} {kind:13} {name} on {ground}: {value:.2f}:1 (≥ {needed})"
            if not ok and exempt:
                line += " below on purpose"
            elif not ok:
                failures.append(line)
                line += "  FAIL"
            if not quiet or (not ok and not exempt):
                print(line)
    for problem in problems:
        print(problem)
    print(f"contrast: {checked} pairs in {len(themes)} themes, {len(failures)} failed, {len(problems)} unknown grounds")
    return not failures and not problems


def main(argv):
    quiet = "--quiet" in argv
    args = [a for a in argv if not a.startswith("--")]
    path = args[0] if args else pathlib.Path(__file__).resolve().parents[1] / "system" / "tokens.json"
    return 0 if check(path, quiet) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
