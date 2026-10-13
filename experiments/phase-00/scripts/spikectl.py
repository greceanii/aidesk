#!/usr/bin/env python3
"""Client for the spike control socket.

As a library: `from spikectl import Spike`. As a CLI:
    spikectl.py <cmd> [json-args]      e.g. spikectl.py screen '{"name":"s1"}'
"""
import json
import os
import re
import socket
import sys
import time

DEFAULT_SOCKET = f"/private/tmp/aidesk-spike-{os.getuid()}/control.sock"


class SpikeError(RuntimeError):
    pass


class Spike:
    def __init__(self, path=DEFAULT_SOCKET):
        self.path = path

    def call(self, cmd, **args):
        args["cmd"] = cmd
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
            sock.settimeout(10)
            sock.connect(self.path)
            sock.sendall(json.dumps(args).encode() + b"\n")
            data = b""
            while not data.endswith(b"\n"):
                chunk = sock.recv(65536)
                if not chunk:
                    break
                data += chunk
        reply = json.loads(data)
        if not reply.get("ok"):
            raise SpikeError(f"{cmd}: {reply.get('error')}")
        return reply

    def wait_ready(self, timeout=15):
        deadline = time.time() + timeout
        while time.time() < deadline:
            try:
                return self.call("ping")
            except (OSError, SpikeError, json.JSONDecodeError):
                time.sleep(0.2)
        raise SpikeError("spike did not start")

    def screen_text(self, name):
        return "\n".join(self.call("screen", name=name)["rows"])

    def wait_screen(self, name, pattern, timeout=20, flags=0):
        deadline = time.time() + timeout
        text = ""
        while time.time() < deadline:
            text = self.screen_text(name)
            if re.search(pattern, text, flags):
                return text
            time.sleep(0.2)
        raise SpikeError(f"timeout waiting for {pattern!r} in {name}; screen:\n{text}")

    def wait_exit(self, name, timeout=10):
        deadline = time.time() + timeout
        while time.time() < deadline:
            for s in self.call("list")["sessions"]:
                if s["name"] == name and s["exited"]:
                    return s
            time.sleep(0.1)
        raise SpikeError(f"{name} did not exit")


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    args = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
    reply = Spike(os.environ.get("SPIKE_SOCKET", DEFAULT_SOCKET)).call(sys.argv[1], **args)
    if sys.argv[1] == "screen":
        print("\n".join(reply["rows"]))
        del reply["rows"]
    print(json.dumps(reply, ensure_ascii=False, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
