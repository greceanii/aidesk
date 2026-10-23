#!/usr/bin/python3 -I
"""Lifecycle checks of phase 10 that need whole app processes.

Every check makes its own data directory under a new temporary folder and
starts its own copies of the app with `--data-root`: it never reads or
touches the user's data in Application Support, and it signals only the
processes it started (by PID, never by name).

  second-copy  RISKS Q34: a copy A with three live fixture sessions; a copy B
               on the same data quits at once, says why, and writes nothing
               (no file, no event socket, no run marked interrupted, no event).
  unlocked-copy  the lock file of A made read-only, so a copy C cannot take
               the lock at all: C runs on memory only and touches nothing of
               A's (no file, no event socket, no run marked interrupted).
  kill-ui      kill -9 of A: its runs' programs end with it (the PTY closes),
               the kernel releases the lock, and the next launch restores the
               sessions with the runs interrupted and starts nothing; the
               killed copy's event socket is removed and a hook of an agent
               started after the restart reaches the new copy (10.8).

Usage: Scripts/recovery.py --app <AIDesk.app> --fixtures <app/Fixtures> [check ...]
Prints one line per check and a JSON summary; exit status 1 when one fails.
"""

import argparse
import json
import os
import shutil
import signal
import sqlite3
import subprocess
import sys
import tempfile
import time
import uuid


def write_projects(data, folders):
    records = []
    for index, folder in enumerate(folders):
        os.makedirs(folder, exist_ok=True)
        records.append({
            "id": str(uuid.uuid4()).upper(), "name": os.path.basename(folder), "rootPath": folder,
            "isFavorite": False, "sortOrder": index, "createdAt": "2026-10-22T08:00:00.000Z",
        })
    os.makedirs(data, exist_ok=True)
    with open(os.path.join(data, "projects.json"), "w") as file:
        json.dump({"formatVersion": 1, "projects": records}, file)


def query(data, sql):
    """Reads the copy's database read-only (it is a WAL database)."""
    path = os.path.join(data, "metadata.sqlite")
    connection = sqlite3.connect(f"file:{path}?mode=ro", uri=True, timeout=5)
    try:
        return connection.execute(sql).fetchall()
    finally:
        connection.close()


def wait_for(condition, timeout, step=0.25):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            value = condition()
            if value:
                return value
        except sqlite3.Error:
            pass
        time.sleep(step)
    return None


def alive(pid):
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True


def sockets_of(data, pid):
    """The event sockets of one app process: in the data folder, or in the
    temporary folder when that path is too long for a socket."""
    folders = [os.path.join(data, "sockets"), os.path.join(tempfile.gettempdir(), "aidesk-sockets")]
    return [
        os.path.join(folder, name) for folder in folders if os.path.isdir(folder)
        for name in os.listdir(folder) if name == f"events-{pid}.sock"
    ]


def listing(root):
    """Every file under root with its size, except the database's WAL and
    shared memory, which the running copy A changes by itself."""
    files = {}
    for folder, _, names in os.walk(root):
        for name in names:
            path = os.path.join(folder, name)
            if name.endswith(("-wal", "-shm")):
                continue
            try:
                files[os.path.relpath(path, root)] = os.stat(path).st_size
            except FileNotFoundError:
                pass
    return files


class Copy:
    """One app process this script started."""

    def __init__(self, app, data, logs, name, extra):
        self.log_path = os.path.join(logs, f"{name}.log")
        self.log = open(self.log_path, "w")
        executable = os.path.join(app, "Contents/MacOS/AIDesk")
        self.process = subprocess.Popen(
            [executable, "--data-root", data, *extra], stdout=self.log, stderr=subprocess.STDOUT,
            start_new_session=True)
        self.pid = self.process.pid

    def output(self):
        self.log.flush()
        with open(self.log_path) as file:
            return file.read()

    def end(self, sig=signal.SIGTERM):
        if self.process.poll() is None:
            os.kill(self.pid, sig)
            try:
                self.process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                os.kill(self.pid, signal.SIGKILL)
                self.process.wait()
        self.log.close()


def check_second_copy_and_kill(app, fixtures, work):
    results = []
    data = os.path.join(work, "data")
    write_projects(data, [os.path.join(work, "projects", "recovery-project")])
    common = ["--fixtures", fixtures, "--side-panel", "session", "--appearance", "light"]
    first = Copy(app, data, work, "first", [*common, "--seed-fixture-sessions", "3"])
    try:
        live = wait_for(
            lambda: (rows := query(data, "select id, leaderPid from run where state = 'running'")) and len(rows) == 3
            and rows, 30)
        if not live:
            results.append(("second-copy", False, "the first copy did not start its three runs: " + first.output()[-400:]))
            return results
        # The batches of the start settle before the snapshot.
        time.sleep(1.5)
        before_files = listing(data)
        before_events = query(data, "select count(*), coalesce(max(sequence), 0) from sessionEvent")[0]
        before_interrupted = query(data, "select count(*) from sessionEvent where kind = 'runInterrupted'")[0][0]

        start = time.monotonic()
        second = Copy(app, data, work, "second", [*common, "--already-running-quietly"])
        try:
            second.process.wait(timeout=20)
        except subprocess.TimeoutExpired:
            second.end(signal.SIGKILL)
            results.append(("second-copy", False, "the second copy did not quit"))
            return results
        took = time.monotonic() - start
        said = second.output()
        second.log.close()
        time.sleep(1.0)
        after_files = listing(data)
        after_events = query(data, "select count(*), coalesce(max(sequence), 0) from sessionEvent")[0]
        after_interrupted = query(data, "select count(*) from sessionEvent where kind = 'runInterrupted'")[0][0]
        still_running = query(data, "select count(*) from run where state = 'running'")[0][0]
        socket_names = [name for name in os.listdir(os.path.join(data, "sockets"))] if os.path.isdir(
            os.path.join(data, "sockets")) else []
        problems = []
        if second.process.returncode != 0:
            problems.append(f"exit status {second.process.returncode}")
        if f"pid {first.pid} holds" not in said:
            problems.append("it did not name the first copy: " + said.strip()[-200:])
        if set(after_files) - set(before_files):
            problems.append(f"new files {sorted(set(after_files) - set(before_files))}")
        if any(str(second.pid) in name for name in socket_names):
            problems.append("it made an event socket")
        if after_interrupted != before_interrupted or still_running != 3:
            problems.append(f"runs marked interrupted ({after_interrupted - before_interrupted}), {still_running} running")
        if after_events != before_events:
            problems.append(f"events written: {before_events} -> {after_events}")
        if not alive(first.pid):
            problems.append("the first copy ended")
        results.append((
            "second-copy", not problems,
            "; ".join(problems) or f"quit in {took:.1f} s, exit 0, named pid {first.pid}; 0 files, 0 events, "
            f"0 interrupted, the first copy's 3 runs still running"))

        results.append(check_unlocked_copy(app, data, work, common, first))

        # kill -9 of the first copy: the PTYs close, so the programs get SIGHUP.
        leaders = [pid for _, pid in live if pid]
        had_socket = bool(sockets_of(data, first.pid))
        os.kill(first.pid, signal.SIGKILL)
        first.process.wait()
        stale = sockets_of(data, first.pid)
        gone = wait_for(lambda: not any(alive(pid) for pid in leaders), 10)
        results.append((
            "kill-ui-children", bool(gone),
            f"{len(leaders)} run programs ended with the app" if gone else
            f"still alive: {[pid for pid in leaders if alive(pid)]}"))

        result = os.path.join(work, "relaunch.json")
        start = time.monotonic()
        relaunch = Copy(app, data, work, "relaunch", [*common, "--perf-launch", result])
        try:
            relaunch.process.wait(timeout=60)
        except subprocess.TimeoutExpired:
            relaunch.end(signal.SIGKILL)
        restored = json.load(open(result)) if os.path.exists(result) else {}
        states = dict(query(data, "select state, count(*) from run group by state"))
        interrupted = query(
            data, "select count(*) from sessionEvent where kind = 'runInterrupted' and metadata like '%the app ended while the run was live%'")[0][0]
        problems = []
        if "refused" in relaunch.output() or "already running" in relaunch.output():
            problems.append("the lock of the killed copy was still held")
        if restored.get("sessions") != 3 or restored.get("runsStarted") != 0 or restored.get("liveRuns") != 0:
            problems.append(f"restored {restored}")
        if states.get("running", 0) != 0 or states.get("unknown", 0) != 3:
            problems.append(f"run states {states}")
        if interrupted < 3:
            problems.append(f"{interrupted} interrupted events")
        results.append((
            "kill-ui-restart", not problems,
            "; ".join(problems) or f"relaunched in {time.monotonic() - start:.1f} s: 3 sessions restored, "
            f"3 runs interrupted (unknown), 0 runs started, problem '{restored.get('problem', '')}'"))

        # The event transport after the restart: the killed copy's socket is
        # gone and an agent started now reaches the new copy's socket.
        agents = Copy(app, data, work, "agents", [*common, "--seed-agent-sessions", "1"])
        try:
            ready = wait_for(lambda: query(
                data, "select count(*) from run where state = 'running'")[0][0] == 1, 30)
            before = query(data, "select count(*) from sessionEvent where source = 'providerHook'")[0][0]
            actions = os.path.join(data, "agents", "Agent 1")
            os.makedirs(actions, exist_ok=True)
            with open(os.path.join(actions, "0001.event"), "w") as file:
                file.write("hook UserPromptSubmit")
            arrived = wait_for(lambda: query(
                data, "select count(*) from sessionEvent where source = 'providerHook'")[0][0] > before, 20)
            problems = []
            if not had_socket or not stale:
                problems.append(f"the killed copy's socket was {'missing' if not had_socket else 'already gone'}")
            if any(os.path.exists(path) for path in stale):
                problems.append("the killed copy's socket was not removed at the next launch")
            if not sockets_of(data, agents.pid):
                problems.append("the new copy has no event socket")
            if not ready or not arrived:
                problems.append("the agent's hook did not reach the new copy" if ready else "the agent did not start")
            results.append((
                "events-after-restart", not problems,
                "; ".join(problems) or "the killed copy's socket removed at the next launch; a hook of an agent "
                "started after the restart was accepted and logged"))
        finally:
            agents.end(signal.SIGKILL)
    finally:
        first.end(signal.SIGKILL)
    return results


def check_unlocked_copy(app, data, work, common, first):
    """A copy that cannot open the lock file must not open the data either."""
    lock = os.path.join(data, "AIDesk.lock")
    before_files = listing(data)
    before_events = query(data, "select count(*), coalesce(max(sequence), 0) from sessionEvent")[0]
    os.chmod(lock, 0o400)
    unlocked = Copy(app, data, work, "unlocked", common)
    try:
        # Long enough to restore the saved state, where a copy on the data
        # would mark the first copy's live runs interrupted.
        time.sleep(8)
        running = unlocked.process.poll() is None
        after_files = listing(data)
        after_events = query(data, "select count(*), coalesce(max(sequence), 0) from sessionEvent")[0]
        still_running = query(data, "select count(*) from run where state = 'running'")[0][0]
        problems = []
        if not running:
            problems.append(f"it quit (exit status {unlocked.process.returncode})")
        if set(after_files) - set(before_files):
            problems.append(f"new files {sorted(set(after_files) - set(before_files))}")
        if sockets_of(data, unlocked.pid):
            problems.append("it made an event socket")
        if after_events != before_events or still_running != 3:
            problems.append(f"events {before_events} -> {after_events}, {still_running} running")
        if not alive(first.pid):
            problems.append("the first copy ended")
        return (
            "unlocked-copy", not problems,
            "; ".join(problems) or "ran on memory only for 8 s: 0 files, 0 events, no socket, "
            "the first copy's 3 runs still running")
    finally:
        unlocked.end(signal.SIGKILL)
        os.chmod(lock, 0o600)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--app", required=True)
    parser.add_argument("--fixtures", required=True)
    parser.add_argument("--keep", action="store_true", help="keep the temporary folder")
    parser.add_argument("checks", nargs="*", default=["second-copy"])
    options = parser.parse_args()
    work = tempfile.mkdtemp(prefix="aidesk-recovery-")
    results = []
    try:
        if {"second-copy", "unlocked-copy", "kill-ui"} & set(options.checks):
            results += check_second_copy_and_kill(os.path.abspath(options.app), os.path.abspath(options.fixtures), work)
    finally:
        if options.keep:
            print(f"kept {work}")
        else:
            shutil.rmtree(work, ignore_errors=True)
    for name, passed, detail in results:
        print(f"{'PASS' if passed else 'FAIL'} {name}: {detail}")
    print(json.dumps({name: passed for name, passed, _ in results}))
    return 0 if results and all(passed for _, passed, _ in results) else 1


if __name__ == "__main__":
    sys.exit(main())
