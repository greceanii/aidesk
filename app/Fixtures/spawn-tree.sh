#!/bin/zsh
# Starts a child and a grandchild in the fixture's process group and prints
# their PIDs. With --wait it waits for them; otherwise it exits at once and
# leaves them behind, as a careless program would.
sleep 1000 &
echo "CHILD $!"
zsh -c 'sleep 1001 & echo "GRANDCHILD $!"; wait' &
sleep 0.2
echo "TREE-READY"
if [[ "$1" == "--wait" ]]; then
  wait
fi
