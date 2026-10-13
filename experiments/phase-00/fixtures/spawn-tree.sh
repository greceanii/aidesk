#!/bin/zsh
# Starts a child and a grandchild that would outlive a careless kill.
sleep 1000 &
child=$!
zsh -c 'sleep 1001 & echo "GRANDCHILD $!"; wait' &
echo "CHILD $child"
echo "TREE-READY"
wait
