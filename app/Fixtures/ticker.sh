#!/bin/zsh -f
# Prints "tick <n> <padding>" every <interval> seconds (default 0.1) until
# killed. zselect waits without starting a sleep process per tick.
zmodload zsh/zselect
interval=${1:-0.1}
typeset -i centiseconds=$(( interval * 100 ))
i=0
while true; do
  (( i++ ))
  print -r -- "tick $i ................................................................"
  zselect -t $centiseconds
done
