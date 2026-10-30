#!/usr/bin/env python3
"""F11, the app icon: direction B, the user's choice of 2026-10-30, from the drawing of the boards.

Writes the two drawings to design/system/brand/app-icon/ and every size of
app/AIDesk/Assets.xcassets/AppIcon.appiconset. Renders with headless Chrome,
a transparent background, no shadow (macOS draws its own).

Usage: python3 design/scripts/app_icon.py   (Python 3.9, standard library only)
"""

import importlib.util
import json
import pathlib
import subprocess
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("requests_boards", HERE / "requests.py")
R = importlib.util.module_from_spec(spec)
spec.loader.exec_module(R)

CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
REPO = HERE.parents[1]
BRAND = REPO / "design" / "system" / "brand" / "app-icon"
SET = REPO / "app" / "AIDesk" / "Assets.xcassets" / "AppIcon.appiconset"
# (points, scale): the sizes of a macOS app icon.
SIZES = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]
DIRECTION = "B"


def drawing(small):
    art, ground = R.icon_art(DIRECTION, small)
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'
            f'<rect x="100" y="100" width="824" height="824" rx="185" fill="{ground}"/>{art}</svg>\n')


def render(svg, pixels, out, folder):
    page = pathlib.Path(folder) / "icon.html"
    sized = svg.replace('width="1024" height="1024"', f'width="{pixels}" height="{pixels}"', 1)
    page.write_text(f'<!doctype html><style>html,body{{margin:0;background:transparent}}svg{{display:block}}</style>{sized}', encoding="utf-8")
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
                    "--default-background-color=00000000", f"--window-size={pixels},{pixels}", f"--screenshot={out}",
                    f"--user-data-dir={folder}/profile", f"file://{page}"], check=True, capture_output=True, timeout=60)


def main():
    BRAND.mkdir(parents=True, exist_ok=True)
    SET.mkdir(parents=True, exist_ok=True)
    full, small = drawing(False), drawing(True)
    (BRAND / "icon.svg").write_text(full, encoding="utf-8")
    (BRAND / "icon-small.svg").write_text(small, encoding="utf-8")
    images = []
    with tempfile.TemporaryDirectory() as folder:
        for points, scale in SIZES:
            pixels = points * scale
            name = f"icon_{points}x{points}{'@2x' if scale == 2 else ''}.png"
            # The drawing for small sizes up to 32 pt on screen, as on the boards.
            render(small if points <= 32 else full, pixels, SET / name, folder)
            images.append({"filename": name, "idiom": "mac", "scale": f"{scale}x", "size": f"{points}x{points}"})
    contents = {"images": images, "info": {"author": "xcode", "version": 1}}
    (SET / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n", encoding="utf-8")
    print(f"{len(images)} sizes written")


if __name__ == "__main__":
    main()
