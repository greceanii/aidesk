#!/bin/zsh -f
# Reports the terminal size at start and after every SIGWINCH.
report() { echo "SIZE $(stty size)"; }
trap report WINCH
report
zmodload zsh/zselect
while true; do zselect -t 20; done
