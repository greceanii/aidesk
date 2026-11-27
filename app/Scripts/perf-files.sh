#!/bin/zsh
# The file measurements of phase 06: the Release app, started like Finder on a
# data directory of its own, opens a generated project of about 58 000 files
# (vendor and node_modules included) and measures the tree, Find File,
# opening large files with highlighting, editing one, and a storm of 25 000
# file changes (`AIDesk/Diagnostics/PerfFiles.swift`). Keep the window on
# screen and do not use the Mac meanwhile (about a minute after the build).
# The project and the data are in temporary directories, removed at the end.
# Usage: Scripts/perf-files.sh [--large] [--git]
#   --large  50 000 more files in `packages/` (over 100 000 in all; phase 22, F41)
#   --git    the project is a Git repository with every file committed (a Git
#            of the fixture's own: no user or system configuration)
set -euo pipefail
source "${0:A:h}/common.sh"
large=0
with_git=0
for argument in "$@"; do
  case $argument in
    --large) large=1 ;;
    --git) with_git=1 ;;
    *) echo "unknown option: $argument" >&2; exit 2 ;;
  esac
done
app=$("${0:A:h}/build.sh" Release | tail -1)
out_dir="$build_dir/perf-files/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out_dir"
work=$(mktemp -d "${TMPDIR:-/tmp}/aidesk-perf-files.XXXXXX")
trap 'rm -rf "$work"' EXIT
project="$work/Billing Platform"
mkdir -p "$work/data" "$project"

echo "perf-files: writing the project"
/usr/bin/python3 -I - "$project" "$large" <<'PY'
import os, sys
root = sys.argv[1]
large = sys.argv[2] == "1"
def write(path, text):
    full = os.path.join(root, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "w") as f:
        f.write(text)
block = """    /**
     * Returns the payments of a report page.
     */
    #[Route('/billing/report/{id}', methods: ['GET'])]
    public function page%d(Request $request, int $limit = 20): JsonResponse
    {
        // Only the user's own payments.
        $payments = Payment::query()->where('user_id', $request->user()->id)->where("amount", '>', %d * 1.5)
            ->latest()->paginate($limit);
        return response()->json(['data' => $payments, 'page' => %d, 'ok' => true, "note" => "paid\\n"]);
    }

"""
# src: 150 modules x 20 classes
kinds = ["Controller", "Model", "Service", "Repository", "Event", "Job", "Request", "Policy", "Mail", "Seeder"]
for module in range(150):
    for number in range(20):
        name = ["Billing", "Invoice", "Payment", "Order", "User", "Queue", "Auth", "Cache", "Api", "Report"][module % 10]
        kind = kinds[number % 10]
        write(f"src/{name}{module}/{name}{kind}{number}.php", "<?php\n\nnamespace App;\n\nclass %s%s%d {}\n" % (name, kind, number))
# vendor: 200 packages, 100 sources and 25 tests each
for package in range(200):
    for number in range(100):
        write(f"vendor/vendor{package}/package/src/Class{number}.php", "<?php\nclass Class%d {}\n" % number)
    for number in range(25):
        write(f"vendor/vendor{package}/package/tests/Class{number}Test.php", "<?php\n")
# node_modules: 1000 packages, 30 files each
for package in range(1000):
    write(f"node_modules/pkg{package}/package.json", '{"name": "pkg%d"}\n' % package)
    for number in range(29):
        write(f"node_modules/pkg{package}/lib/file{number}.js", "module.exports = %d;\n" % number)
# large files: a PHP file just under the 1 Mi character limit, JSON above it, and a 12 MB dump
text = "<?php\n\nnamespace App\\Http\\Controllers;\n\nfinal class BillingReportController extends Controller\n{\n"
number = 0
while len(text) + len(block) < 1024 * 1024 - 4096:
    text += block % (number, number, number)
    number += 1
write("big/BillingReportController.php", text + "}\n")
# The same text as plain text: what highlighting adds to the memory.
write("big/BillingReportController.txt", text + "}\n")
item = '    {"id": %d, "name": "Payment %d", "amount": %d.5, "paid": true, "note": null, "tags": ["a", "b"]},\n'
write("big/report.json", "[\n" + "".join(item % (i, i, i) for i in range(55000)) + "    {}\n]\n")
write("big/dump.sql", "INSERT INTO payments VALUES (1, 'x');\n" * 330000)
write("README.md", "# Billing Platform\n")
# A file with a long path, for the Copy Path/Reference menu (phase 22, F41).
write("src/Modules/BillingReporting/Infrastructure/Persistence/Doctrine/Repositories/Quarterly/"
      "InvoiceAggregates/QuarterlyInvoiceAggregateRepositoryImplementation.php", "<?php\n")
if large:
    for package in range(500):
        for number in range(100):
            write(f"packages/pkg{package}/src/Unit{number}.ts", "export const n = %d;\n" % number)
PY
echo "perf-files: $(find "$project" -type f | wc -l | tr -d ' ') files"
if (( with_git )); then
  echo "perf-files: committing the project to a Git repository of its own"
  mkdir -p "$work/git-home"
  fixture_git() {
    env -i PATH=/usr/bin:/bin HOME="$work/git-home" GIT_CONFIG_NOSYSTEM=1 \
      git -C "$project" -c user.name=perf -c user.email=perf@example.invalid "$@" >/dev/null
  }
  fixture_git init -q -b main
  fixture_git add -A
  fixture_git commit -q -m fixture
fi
env -i HOME="$HOME" USER="$USER" LOGNAME="${LOGNAME:-$USER}" SHELL="${SHELL:-/bin/zsh}" TMPDIR="$TMPDIR" \
  PATH=/usr/bin:/bin:/usr/sbin:/sbin \
  /usr/bin/open -n -W "$app" --args --data-root "$work/data" --notifications record \
  --perf-files "$out_dir/result.json" --perf-project "$project"
/usr/bin/python3 -I - "$out_dir/result.json" <<'PY'
import json, sys
r = json.load(open(sys.argv[1]))
for key in sorted(r):
    print(f"{key}: {r[key]}")
PY
echo "results: ${out_dir#$app_dir/}"
