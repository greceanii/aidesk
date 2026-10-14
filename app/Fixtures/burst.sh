#!/bin/zsh -f
# Writes <n> numbered lines (default 100000) of 80 bytes as fast as the
# terminal reads them, then waits for Enter.
n=${1:-100000}
padding=${(l:60::x:)}
for (( i = 1; i <= n; i++ )); do
  print -r -- "burst line ${(l:8::0:)i} $padding"
done
print -r -- "BURST-DONE $n"
read -r line
