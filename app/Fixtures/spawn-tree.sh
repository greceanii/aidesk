#!/bin/zsh -f
# Starts a child and a grandchild in the fixture's process group and prints
# their PIDs. With --wait it waits for them; otherwise it exits at once and
# leaves them behind, as a careless program would.
sleep 1000 &
echo "CHILD $!"
# The grandchild's PID comes back through the coprocess pipe, so TREE-READY is
# printed only after both processes exist, however slow the machine is.
coproc zsh -f -c 'sleep 1001 & echo "GRANDCHILD $!"; wait'
read -p grandchild
echo "$grandchild"
echo "TREE-READY"
if [[ "$1" == "--wait" ]]; then
  wait
fi
