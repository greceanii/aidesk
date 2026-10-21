#!/usr/bin/env python3
"""Compares a repository folder of design/ with the files read back from its artifact.

The published artifact keeps the content under `project/`; `design/system/` and
`design/prototype/` hold the same files without that level. The comparison is
by SHA-256 of the bytes. Files the artifact type generates (`tokens.css`,
`manifest.json`, `api/`) and the installed copy of the system (`ds/`) are left out.

Usage:
    python3 design/scripts/same_files.py design/prototype <read-back folder>/project
Exit status 1 when a file differs or is missing on either side. Python 3.9, standard library only.
"""

import hashlib
import pathlib
import sys

GENERATED = ("tokens.css", "manifest.json")
SKIPPED_FOLDERS = ("api", "ds")


def listing(root):
    files = {}
    for path in sorted(root.rglob("*")):
        relative = path.relative_to(root)
        if path.is_dir() or relative.parts[0] in SKIPPED_FOLDERS or relative.as_posix() in GENERATED:
            continue
        if any(part.startswith(".") for part in relative.parts):
            continue
        files[relative.as_posix()] = hashlib.sha256(path.read_bytes()).hexdigest()
    return files


def main(argv):
    if len(argv) != 2:
        print(__doc__)
        return 2
    repository, published = (listing(pathlib.Path(a)) for a in argv)
    problems = 0
    for name in sorted(set(repository) | set(published)):
        mine, theirs = repository.get(name), published.get(name)
        if mine == theirs:
            print(f"same     {name}")
        else:
            problems += 1
            state = "only in the repository" if theirs is None else "only published" if mine is None else "differs"
            print(f"{state:8} {name}")
    print(f"{len(repository)} repository files, {len(published)} published files, {problems} differences")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
