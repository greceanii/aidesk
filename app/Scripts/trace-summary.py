"""Summarises a Time Profiler trace of AIDesk (phase 09.5): where the main
thread and the other threads spent their samples.

Usage:
  xcrun xctrace export --input <file.trace> \
    --xpath '/trace-toc/run[@number="1"]/data/table[@schema="time-profile"]' > tp.xml
  python3 -I Scripts/trace-summary.py tp.xml [top] [app]

Prints, per thread kind (main / other), the total sampled time, the symbols
with the most self time and the AIDesk / SwiftUI / AppKit / SwiftTerm frames
with the most inclusive time (each counted once per sample).
"""
import collections
import sys
import xml.etree.ElementTree as ET

path = sys.argv[1]
top = int(sys.argv[2]) if len(sys.argv) > 2 else 15
# "app" as the third argument: inclusive time of AIDesk's own frames only.
only_app = len(sys.argv) > 3 and sys.argv[3] == "app"
frames = {}      # id -> (name, binary)
binaries = {}    # id -> name
threads = {}     # id -> label
weights = {}     # id -> ns
backtraces = {}  # id -> [frame ids]
self_time = collections.defaultdict(collections.Counter)
inclusive = collections.defaultdict(collections.Counter)
totals = collections.Counter()
main_tid = None
INTERESTING = ("AIDesk",) if only_app else (
    "AIDesk", "SwiftUI", "AppKit", "SwiftTerm", "AttributeGraph", "QuartzCore", "CoreText", "GRDB", "libsqlite3")
GENERIC = ("main", "AIDeskApp.$main", "<deduplicated_symbol>")


def frame_of(el):
    fid = el.get("id") or el.get("ref")
    if el.get("id"):
        binary = el.find("binary")
        bname = ""
        if binary is not None:
            bid = binary.get("id") or binary.get("ref")
            if binary.get("id"):
                binaries[bid] = binary.get("name", "")
            bname = binaries.get(bid, "")
        frames[fid] = (el.get("name", "?"), bname)
    return fid


for _, row in ET.iterparse(path, events=("end",)):
    if row.tag != "row":
        continue
    thread = row.find("thread")
    tid = thread.get("id") or thread.get("ref")
    if thread.get("id"):
        threads[tid] = thread.get("fmt", "")
    weight_el = row.find("weight")
    wid = weight_el.get("id") or weight_el.get("ref")
    if weight_el.get("id"):
        weights[wid] = int(weight_el.text)
    bt = row.find("backtrace")
    if bt is None:
        row.clear()
        continue
    bid = bt.get("id") or bt.get("ref")
    if bt.get("id"):
        backtraces[bid] = [frame_of(f) for f in bt.findall("frame")]
    stack = backtraces.get(bid, [])
    names = [frames.get(f, ("?", "")) for f in stack]
    # The main thread is the one whose stack ends in the app's main / NSApplicationMain.
    kind = "main" if any(n[0] in ("NSApplicationMain", "main") or "NSApplication run" in n[0] for n in names) else "other"
    w = weights.get(wid, 0)
    totals[kind] += w
    if names:
        self_time[kind][f"{names[0][0]}  [{names[0][1]}]"] += w
    seen = set()
    for name, binary in names:
        if any(binary.startswith(i) for i in INTERESTING) and name not in seen and not name.startswith(GENERIC):
            seen.add(name)
            inclusive[kind][f"{name[:110]}  [{binary}]"] += w
    row.clear()

for kind in ("main", "other"):
    print(f"== {kind} thread(s): {totals[kind] / 1e6:.0f} ms sampled")
    print("  self:")
    for name, w in self_time[kind].most_common(top):
        print(f"    {w / 1e6:8.1f} ms  {name}")
    print("  inclusive (app and UI frameworks):")
    for name, w in inclusive[kind].most_common(top):
        print(f"    {w / 1e6:8.1f} ms  {name}")
