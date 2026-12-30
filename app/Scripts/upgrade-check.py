#!/usr/bin/python3 -I
"""An update and a rollback on the same data (phase 12, A29), in a new
temporary folder: never the user's data, and only processes it started.

The old app seeds a database, the new app opens it, then the old app opens it
again. The projects and sessions, the schema and `projects.json` must stay.

Usage: Scripts/upgrade-check.py --old <AIDesk.app> --new <AIDesk.app>
Exit status 1 when something changed.
"""
import argparse
import os
import shutil
import signal
import sqlite3
import subprocess
import sys
import tempfile
import time

QUERIES = {
    "projects": "SELECT id, name, rootPath FROM project ORDER BY id",
    "sessions": "SELECT id, projectId, provider, title, createdAt FROM session ORDER BY id",
    "runs": "SELECT id, sessionId, startedAt FROM run ORDER BY id",
    "schema": "SELECT identifier FROM grdb_migrations ORDER BY identifier",
}


def snapshot(data):
    connection = sqlite3.connect(f"file:{os.path.join(data, 'metadata.sqlite')}?mode=ro", uri=True, timeout=5)
    try:
        result = {name: connection.execute(sql).fetchall() for name, sql in QUERIES.items()}
    finally:
        connection.close()
    path = os.path.join(data, "projects.json")
    result["projects.json"] = open(path).read() if os.path.exists(path) else None
    return result


def run(app, data, logs, name, extra, ready):
    """Starts the app until `ready()`, then ends it as a person would (SIGTERM)."""
    with open(os.path.join(logs, f"{name}.log"), "w") as log:
        process = subprocess.Popen(
            [os.path.join(app, "Contents/MacOS/AIDesk"), "--data-root", data, *extra],
            stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        deadline = time.monotonic() + 60
        reached = False
        while time.monotonic() < deadline and process.poll() is None:
            try:
                if ready():
                    reached = True
                    break
            except (sqlite3.Error, OSError):
                pass
            time.sleep(0.5)
        time.sleep(3)
        alive = process.poll() is None
        if alive:
            os.kill(process.pid, signal.SIGTERM)
            try:
                process.wait(timeout=20)
            except subprocess.TimeoutExpired:
                os.kill(process.pid, signal.SIGKILL)
                process.wait()
    return reached and alive


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--old", required=True)
    parser.add_argument("--new", required=True)
    args = parser.parse_args()
    root = tempfile.mkdtemp(prefix="aidesk upgrade ")
    failed = []
    try:
        data = os.path.join(root, "data with spaces")
        os.makedirs(data)
        seeded = lambda: len(snapshot(data)["sessions"]) == 12
        if not run(args.old, data, root, "old", ["--seed-store", "3x4"], seeded):
            print("FAIL: the old app did not seed the data")
            return 1
        before = snapshot(data)
        print(f"old: {len(before['projects'])} projects, {len(before['sessions'])} sessions, "
              f"{len(before['schema'])} migrations")
        for step, app in (("update", args.new), ("rollback", args.old)):
            if not run(app, data, root, step, [], lambda: True):
                failed.append(f"{step}: the app did not stay up")
                continue
            after = snapshot(data)
            changed = [name for name in QUERIES if after[name] != before[name]]
            if after["projects.json"] != before["projects.json"]:
                changed.append("projects.json")
            print(f"{step}: {'kept' if not changed else 'CHANGED ' + ', '.join(changed)}")
            failed += [f"{step}: {name}" for name in changed]
        if failed:
            print("FAIL: " + "; ".join(failed))
        return 1 if failed else 0
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
