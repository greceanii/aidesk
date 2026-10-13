#!/usr/bin/env python3
"""Helpers to watch signals and hook events of one session while a CLI works."""
import os, sys, time
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "scripts"))
from spikectl import Spike

s = Spike()


class Watch:
    def __init__(self, name):
        self.name = name
        self.sig_next = s.call("signals", name=name)["next"]
        self.ev_next = s.call("events")["next"]
        self.t0 = time.time()
        self.log = []

    def poll(self):
        sig = s.call("signals", name=self.name, since=self.sig_next)
        self.sig_next = sig["next"]
        if sig["dropped"]:
            self.log.append((round(time.time() - self.t0, 2), "sig", "lost", f'{sig["dropped"]} dropped before read'))
        for x in sig["signals"]:
            if x["kind"] == "osc" and x["detail"].startswith(("0;", "2;")):
                continue  # titles are also recorded as "title"
            self.log.append((round(x["t"] - self.t0, 2), "sig", x["kind"], x["detail"][:90]))
        ev = s.call("events", since=self.ev_next)
        self.ev_next = ev["next"]
        if ev["dropped"]:
            self.log.append((round(time.time() - self.t0, 2), "hook", "lost", f'{ev["dropped"]} dropped before read'))
        for e in ev["events"]:
            sm = e["summary"]
            self.log.append((round(e["t"] - self.t0, 2), "hook", f'{e["provider"]}:{e["event"]}',
                             f'accepted={e["accepted"]}/{e["reason"]} sid={e["sessionID"][:8]} run={e["runID"][:8]} '
                             f'payload_session={str(sm.get("session_id"))[:8]} type={sm.get("notification_type")} src={sm.get("source")} msg={sm.get("message","")[:40]}'))
        return ev["events"]

    def until(self, predicate, timeout):
        deadline = time.time() + timeout
        while time.time() < deadline:
            events = self.poll()
            if any(predicate(e) for e in events):
                return True
            time.sleep(0.25)
        return False

    def dump(self):
        for row in self.log:
            print(*row)
