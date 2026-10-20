#!/bin/zsh
# The Git measurements of phase 07: the Release app, started like Finder on a
# data directory of its own, shows a generated repository of about 40 000
# tracked files with changes, its diffs, an agent writing and staging in it,
# and five closed projects whose files keep changing
# (`AIDesk/Diagnostics/PerfGit.swift`). Keep the window on screen and do not
# use the Mac meanwhile (about two and a half minutes after the build). The
# repositories and the data are in a temporary directory, removed at the end.
# Usage: Scripts/perf-git.sh
set -euo pipefail
source "${0:A:h}/common.sh"
app=$("${0:A:h}/build.sh" Release | tail -1)
out_dir="$build_dir/perf-git/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out_dir"
work=$(mktemp -d "${TMPDIR:-/tmp}/aidesk-perf-git.XXXXXX")
trap 'rm -rf "$work"' EXIT
repos="$work/repos"
mkdir -p "$work/data" "$work/home" "$repos/plain"
# The fixtures' own Git: no user or system configuration, a fixed identity.
export HOME="$work/home" GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=Fixture GIT_AUTHOR_EMAIL=fixture@example.invalid \
  GIT_COMMITTER_NAME=Fixture GIT_COMMITTER_EMAIL=fixture@example.invalid

echo "perf-git: writing the repositories"
/usr/bin/python3 -I - "$repos" <<'PY'
import os, sys
root = sys.argv[1]
def write(repo, path, text):
    full = os.path.join(root, repo, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "w") as f:
        f.write(text)
body = "<?php\n\nnamespace App;\n\nfinal class Class%d\n{\n    public function total(int $count): int\n    {\n        return $count * %d; // sum\n    }\n}\n"
# big: 200 modules x 150 classes, 10 000 vendor files, a 2 MB PHP file, a 6 MB dump
for module in range(200):
    for number in range(150):
        write("big", f"src/Module{module}/Class{number}.php", body % (number, number))
for package in range(100):
    for number in range(100):
        write("big", f"vendor/vendor{package}/src/Class{number}.php", "<?php\nclass V%d {}\n" % number)
block = "    public function page%d(): array\n    {\n        return ['page' => %d, 'ok' => true, \"note\" => \"paid\\n\"];\n    }\n\n"
text = "<?php\n\nfinal class Report\n{\n"
number = 0
while len(text) < 2 * 1024 * 1024:
    text += block % (number, number)
    number += 1
write("big", "big/Report.php", text + "}\n")
write("big", "big/dump.sql", "INSERT INTO payments VALUES (1, 'x');\n" * 170000)
for n in range(1, 21):
    write("big", f"src/Module{n}/Agent{n}.php", "<?php\n")
for repo in range(1, 6):
    for n in range(1, 21):
        write(f"other-{repo}", f"src/Module{n}/Agent{n}.php", "<?php\n")
        write(f"other-{repo}", f"src/Module{n}/Class{n}.php", body % (n, n))
PY
for repo in "$repos"/big "$repos"/other-*; do
  git -C "$repo" init -q -b main
  git -C "$repo" add -A
  git -C "$repo" commit -q -m init
done
echo "perf-git: making the changes"
/usr/bin/python3 -I - "$repos/big" <<'PY'
import os, sys
root = sys.argv[1]
def append(path, text):
    with open(os.path.join(root, path), "a") as f:
        f.write(text)
# 300 changed files, a changed 2 MB file, a changed dump above the diff limit, 200 new files
for module in range(3):
    for number in range(100):
        append(f"src/Module{module}/Class{number}.php", "// changed\n")
append("big/Report.php", "// changed at the end\n")
with open(os.path.join(root, "big/Report.php")) as f:
    text = f.read()
with open(os.path.join(root, "big/Report.php"), "w") as f:
    f.write(text.replace("'page' => 500,", "'page' => 5000,", 1))
append("big/dump.sql", "INSERT INTO payments VALUES (2, 'y');\n")
for number in range(200):
    path = os.path.join(root, f"new/File{number}.php")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write("<?php\n")
PY
echo "perf-git: $(git -C "$repos/big" ls-files | wc -l | tr -d ' ') tracked files, $(git -C "$repos/big" status --porcelain | wc -l | tr -d ' ') changes"
env -i HOME="$(dscl . -read /Users/"$USER" NFSHomeDirectory | awk '{print $2}')" USER="$USER" \
  LOGNAME="${LOGNAME:-$USER}" SHELL="${SHELL:-/bin/zsh}" TMPDIR="$TMPDIR" PATH=/usr/bin:/bin:/usr/sbin:/sbin \
  /usr/bin/open -n -W "$app" --args --data-root "$work/data" --notifications record \
  --perf-git "$out_dir/result.json" --perf-repos "$repos"
/usr/bin/python3 -I - "$out_dir/result.json" <<'PY'
import json, sys
r = json.load(open(sys.argv[1]))
for key in sorted(r):
    print(f"{key}: {r[key]}")
PY
echo "results: ${out_dir#$app_dir/}"
