#!/usr/bin/python3 -I
"""Prints the licenses of the pinned packages, for the release's notices.

Usage: third-party-notices.py <Package.resolved> <SourcePackages/checkouts>
Exit status 1 when a pinned package has no license file: it must not ship
unnoticed.
"""
import json
import os
import sys

NAMES = ("license", "licence", "copying")


def license_of(folder):
    found = sorted(n for n in os.listdir(folder) if n.lower().split(".")[0] in NAMES)
    return os.path.join(folder, found[0]) if found else None


def main(resolved, checkouts):
    folders = {name.lower(): os.path.join(checkouts, name) for name in os.listdir(checkouts)}
    missing = []
    print("AIDesk includes the following open source packages.\n")
    for pin in sorted(json.load(open(resolved))["pins"], key=lambda pin: pin["identity"]):
        folder = folders.get(pin["identity"])
        path = license_of(folder) if folder else None
        if path is None:
            missing.append(pin["identity"])
            continue
        version = pin["state"].get("version") or pin["state"].get("revision")
        print(f"{'=' * 72}\n{pin['identity']} {version}\n{pin['location']}\n{'=' * 72}\n")
        print(open(path, encoding="utf-8", errors="replace").read().strip() + "\n")
    if missing:
        print(f"no license file: {', '.join(missing)}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2]))
