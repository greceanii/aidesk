#!/bin/zsh
# Starts a child and a grandchild that would outlive a careless kill, and a
# process in its own process group.
sleep 1000 &
child=$!
zsh -c 'sleep 1001 & echo "GRANDCHILD $!"; wait' &
# A process in its own process group, like the MCP server Codex starts: the
# SIGHUP sent when the PTY closes reaches only the foreground group.
/usr/bin/python3 -c 'import os, time; os.setpgid(0, 0); time.sleep(1002)' &
echo "OWN-GROUP $!"
echo "CHILD $child"
echo "TREE-READY"
wait
