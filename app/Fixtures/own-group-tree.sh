#!/bin/zsh -f
# Starts a child, a grandchild and a process in its own process group, prints
# their PIDs and waits. The own-group process is what Codex does with MCP
# servers (phase 00, 00.9): the SIGHUP of a closed PTY reaches only the
# foreground group, so it survives unless the runtime ends it.
# With --ignore-term the fixture itself survives SIGTERM and SIGHUP, so a
# stop has to escalate to SIGKILL. Traps, not ignored signals: children
# would inherit an ignored signal.
if [[ "$1" == "--ignore-term" ]]; then
  trap 'echo TERM-IGNORED' TERM
  trap 'echo HUP-IGNORED' HUP
fi
sleep 1000 &
echo "CHILD $!"
coproc zsh -f -c 'sleep 1001 & echo "GRANDCHILD $!"; wait'
read -p grandchild
echo "$grandchild"
# It reports its PID only after it has its own group, so TREE-READY means the
# whole tree is in place.
coproc /usr/bin/python3 -I -c 'import os, time; os.setpgid(0, 0); print("OWN-GROUP", os.getpid(), flush=True); time.sleep(1002)'
read -p own
echo "$own"
echo "TREE-READY"
zmodload zsh/zselect
while true; do zselect -t 100000; done
