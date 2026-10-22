#!/usr/bin/env python3
"""Puts each app picture next to its prototype board (15.12).

The app pictures come from `Scripts/test.sh snapshots` (AIDESK_SNAPSHOT_DIR),
the boards and component cards from a local render of `design/` (headless
Chrome). Each pair is one PNG: the app on the left, the board on the right,
both scaled to the same height, with their names above them.

Usage:
    python3 design/scripts/compare.py <app dir> <boards dir> <cards dir> <out dir>
Needs Pillow. Prints the pairs it made and the app pictures without a board.
"""

import pathlib
import sys

from PIL import Image, ImageDraw

# App picture (without the theme) → board or card (without the theme).
PAIRS = {
    "main": "Main", "split": "Split", "minimum": "Minimum", "split-minimum": "Minimum",
    "panels-hidden": "Panels-Hidden", "popup-all": "Popup-All", "popup-search": "Popup-Search",
    "attention": "Attention", "attention-popup": "Popup-All",
    "history": "History", "history-ended-split": "History", "history-interrupted": "History-Interrupted",
    "files-editor": "Editor-Unsaved", "files-conflict": "Editor-Conflict", "files-search": "Find-File",
    "git-diff": "Changes-Diff", "git-grouped": "Changes-Grouped", "git-no-repository": "No-Git",
    "worktree-sheet": "Worktree-Sheet", "timeline": "Timeline", "timeline-history": "Timeline-Note",
    "no-project": "First-Launch", "problem-banner": "Store-Problem", "settings": "Settings",
    "components": "StatusDot",
}
HEIGHT = 900


def scaled(image):
    ratio = HEIGHT / image.height
    return image.resize((max(1, round(image.width * ratio)), HEIGHT), Image.LANCZOS)


def pair(app_path, board_path, out_path):
    app = scaled(Image.open(app_path).convert("RGB"))
    board = scaled(Image.open(board_path).convert("RGB"))
    gap, label = 24, 28
    canvas = Image.new("RGB", (app.width + gap + board.width, HEIGHT + label), "#808080")
    canvas.paste(app, (0, label))
    canvas.paste(board, (app.width + gap, label))
    draw = ImageDraw.Draw(canvas)
    draw.text((8, 6), "app: " + app_path.name, fill="white")
    draw.text((app.width + gap + 8, 6), "board: " + board_path.name, fill="white")
    canvas.save(out_path)


def main(argv):
    app_dir, boards_dir, cards_dir, out_dir = map(pathlib.Path, argv)
    out_dir.mkdir(parents=True, exist_ok=True)
    unmatched = []
    for app_path in sorted(app_dir.glob("*.png")):
        stem, _, theme = app_path.stem.rpartition("-")
        target = PAIRS.get(stem)
        if target is None:
            unmatched.append(app_path.name)
            continue
        board = boards_dir / f"{target}-{theme}.png"
        if not board.exists():
            board = cards_dir / f"{target}-{theme}.png"
        if not board.exists():
            unmatched.append(app_path.name)
            continue
        pair(app_path, board, out_dir / f"{stem}-{theme}.png")
        print(f"{app_path.name} ↔ {board.name}")
    for name in unmatched:
        print(f"no board: {name}")


if __name__ == "__main__":
    main(sys.argv[1:])
